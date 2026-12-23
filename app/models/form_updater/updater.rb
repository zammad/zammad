# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class FormUpdater::Updater
  # Admin forms set `relation_scope :admin`, so relation fields offer what an admin may choose from
  #   (FormUpdater::Relation#admin_scope) instead of what the user could use as an agent.
  # Defined before the sub paths are loaded: the updaters call it in their class body.
  def self.relation_scope(scope = nil)
    @relation_scope = scope if scope

    @relation_scope || :default
  end

  # Relation fields the model's foreign keys do not show, e.g. the `group_ids` of a has_and_belongs_to_many
  #   association. Defined before the sub paths are loaded, like relation_scope.
  def self.relation_field(name, relation:)
    declared_relation_fields[name.to_s] = { name: name.to_s, relation: relation }.freeze
  end

  def self.declared_relation_fields
    @declared_relation_fields ||= {}
  end

  include Mixin::RequiredSubPaths

  # Context from GraphQL or possibly other environments.
  # It must respond to :current_user and :current_user? for session information (see Gql::Context::CurrentUserAware).
  # It may respond to :schema with an object providing :id_for_object to perform ID mappings like in Gql::ZammadSchema.
  attr_reader :context, :current_user, :requested_relation_field_names, :meta, :data, :id, :object, :result, :flags, :option_signatures

  def initialize(context:, relation_fields:, meta:, data:, id: nil)
    @context         = context
    @meta            = meta
    @data            = data
    @id              = id
    @current_user    = context[:current_user]

    @result            = {}
    @flags             = {}
    @option_signatures = {}

    # Only the names: what a field lists is the server's to decide, see #defined_relation_fields.
    @requested_relation_field_names = Array(relation_fields).pluck(:name)
  end

  # The relation fields the form asks for, of those the updater lists.
  def relation_fields
    @relation_fields ||= defined_relation_fields.slice(*requested_relation_field_names)
  end

  # An `id` in the request reaches this for an updater without an object, so it fails as a regular
  #   GraphQL error, like a missing permission declaration below.
  def object_type
    raise "#{self.class.name} has no object type."
  end

  def self.updaters
    descendants
  end

  # The foreign keys of a model that a relation class lists. Read once per model, as models and relation classes do
  #   not change while the process runs.
  def self.model_relation_fields(model)
    @model_relation_fields ||= {}
    @model_relation_fields[model.name] ||= model.reflect_on_all_associations(:belongs_to).reject(&:polymorphic?).each_with_object({}) do |association, fields|
      field = { name: association.foreign_key.to_s, relation: association.class_name.delete('::') }

      fields[field[:name]] = field.freeze if relation_class(field)
    end.freeze
  end

  # By the field's name first, so that `owner_id` lists through FormUpdater::Relation::Owner, not its attribute's `User`.
  def self.relation_class(relation_field)
    [relation_field[:name].to_s.humanize, relation_field[:relation]].compact_blank.lazy
      .filter_map { |name| "#{RELATION_CLASS_PREFIX}#{name}".safe_constantize }
      .find { |relation_class| relation_class.is_a?(Class) && relation_class < FormUpdater::Relation }
  end

  def self.requires_authentication
    true
  end

  # Every updater states who may use it, an empty list being the explicit choice to allow any user.
  #   Not a NotImplementedError, which GraphQL would not handle, so a missing one is a regular error.
  def self.required_permissions
    raise "#{name} needs to declare its required permissions."
  end

  # The policy query the object of an `id` is loaded with, e.g. :update? for a form that edits it.
  def self.object_pundit_method
    :show?
  end

  def authorized?
    if self.class.required_permissions.present? && !current_user.permissions?(self.class.required_permissions)
      return false
    end

    # The authorized function needs to be implemented for any updaters which have a `id`.
    if id
      @object = Gql::ZammadSchema.authorized_object_from_id id, type: object_type, user: current_user, query: self.class.object_pundit_method
    end

    true
  end

  def resolve
    validate_workflows if self.class.include?(FormUpdater::Concerns::ChecksCoreWorkflow)
    resolve_relation_fields if relation_fields.present?

    handle_updater_flags if self.class.method_defined?(:handle_updater_flags)

    {
      fields:            result,
      flags:             flags,
      option_signatures: option_signatures,
    }
  end

  private

  # The relation fields the updater lists, by name, each a hash of `:name`, `:relation` and optionally `:filter_ids`.
  #   Records a request picks would give a list for every subset of what the user may see, so none comes from it.
  #
  # The relation fields the updater declares, the foreign keys of its model that a relation class lists, e.g. `owner_id`
  #   of a ticket or `calendar_id` of an SLA, and the custom attributes of the model with such a relation.
  def defined_relation_fields
    # Core Workflow narrows a field down in its hash.
    fields = self.class.declared_relation_fields.slice(*requested_relation_field_names).deep_dup
    return fields if method(:object_type).owner == FormUpdater::Updater || object_type.nil?

    fields.merge!(self.class.model_relation_fields(object_type).slice(*(requested_relation_field_names - fields.keys)).deep_dup)

    fields.merge(attribute_relation_fields(requested_relation_field_names - fields.keys))
  end

  # A custom attribute stores its record without a foreign key. Read only for the names the model does not know, as
  #   admins add attributes while the process runs.
  def attribute_relation_fields(names)
    return {} if names.empty?

    # Not ObjectLookup.by_name, which creates the lookup of a model that has none yet.
    lookup_id = ObjectLookup.where(name: object_type.name).select(:id)

    ObjectManager::Attribute.where(object_lookup_id: lookup_id, name: names, active: true).each_with_object({}) do |attribute, fields|
      field = { name: attribute.name, relation: attribute.data_option[:relation] }

      fields[field[:name]] = field if field[:relation].present? && relation_class(field)
    end
  end

  # The object's own value for a form field, and whether the object has one at all. The taskbar
  #   state concerns compare against these to tell a value the user typed from one the object
  #   already holds (see FormUpdater::Concerns::StoresTaskbarState#should_store_field?).
  #
  # Attributes by default. A form whose fields are not attributes of its object overrides them —
  #   FormUpdater::Updater::KnowledgeBase::Answer::Edit does, where the title lives on a
  #   translation and the publication state is derived from three timestamps.
  #
  # The field names come from the request, so a user who may see only part of the object, like a
  #   customer their ticket, gets no further than its attributes visible to them.
  def object_field?(field)
    return false if !object.respond_to?(field)
    return true if !object_authorization.respond_to?(:field_authorized?)

    object_visible_attributes.include?(field.to_s) && object_authorization.field_authorized?(field)
  end

  def object_authorization
    @object_authorization ||= Pundit.policy(current_user, object).public_send(self.class.object_pundit_method)
  end

  def object_visible_attributes
    @object_visible_attributes ||= ObjectManager::Object.new(object.class.name).attributes(current_user, object).pluck(:name)
  end

  def object_field_value(field)
    object[field]
  end

  # And whether that value is the attribute of the same name, which is what lets the comparison
  #   below read both sides through the attribute's type. Overridden together with the two above:
  #   a field an override resolves belongs to that override, even where a column happens to carry
  #   the same name and would cast the value into something else.
  def object_field_attribute?(field)
    object.class.has_attribute?(field)
  end

  # Whether a submitted value differs from the object's own. The form sends JSON, so a date arrives
  #   as "2026-08-14" while the record holds a Date, and those two never compare equal - every round
  #   trip would report a change. A timestamp does compare equal, ActiveSupport coercing the string
  #   in Time#<=>, but only as far as the minute the form is able to express.
  def object_field_changed?(field, value)
    comparable_field_value(field, object_field_value(field)) != comparable_field_value(field, value)
  end

  # Both sides of that comparison read through the attribute's own type, so they are in the terms
  #   the record holds them in. Whole minutes for a timestamp, as
  #   PerformChanges::Action::AttributeUpdates#fetch_new_date_value does and for the same reason:
  #   FORMAT_DATETIME carries seconds in no locale but hu, so the field cannot express what the
  #   record holds below the minute. It costs hu a second-level edit going unstored in the draft.
  def comparable_field_value(field, value)
    return value if !object_field_attribute?(field)

    value = object.class.type_for_attribute(field).cast(value)

    value.acts_like?(:time) ? value.change(usec: 0, sec: 0) : value
  end

  def resolve_relation_fields
    relation_fields.each do |name, relation_field|
      result_initialize_field(name)

      apply_relation_options(name, relation_field)

      ensure_field_value_int(result[relation_field[:name]])
    end
  end

  def apply_relation_options(name, relation_field)
    apply_options(name, -> { relation_options_key(relation_field) }) { relation_options(relation_field) }
  end

  # Also for a field an updater lists by itself, so that its list is kept and signed like those of the relation fields.
  #
  # @param key_source [#call] reads what the list is built from; nil stands for a list that is built with every result
  # @yieldreturn [Array<Hash>] the list, built only where no kept one answers
  def apply_options(name, key_source, &)
    key     = key_source.call
    options = options_to_send(name, FormUpdater::OptionCache.signature(key)) do
      list, key = FormUpdater::OptionCache.fetch(key, key_source, &)

      # A list that had to be built may be of another state than the key read before it.
      option_signatures[name] = FormUpdater::OptionCache.signature(key)

      list
    end

    option_signatures.compact!

    result[name][:options] = options if options
  end

  # A list the form holds already is not sent again: the form names it by the signature it got with it, which stands
  #   for everything the list is built from. A list that lacks the field's value is sent all the same, as the form
  #   clears such a value only against a list that arrives.
  #
  # @param signature [String, nil] nil for a list without one, which is sent with every result
  # @yieldreturn [Array<Hash>] the list, asked for only where it is needed; it may take the signature back
  # @return [Array<Hash>, nil] nil where the form keeps the list it holds
  def options_to_send(name, signature)
    option_signatures[name] = signature if signature

    held   = signature.present? && signature == known_option_signatures[name]
    values = field_values(name)
    return if held && values.empty?

    options = yield
    return if held && option_signatures[name] == signature && values.subset?(FormUpdater::OptionList.selectable_values(options))

    options
  end

  # Anything but a map of signatures names none, so that every list is sent.
  def known_option_signatures
    @known_option_signatures ||= meta[:known_option_signatures].is_a?(Hash) ? meta[:known_option_signatures] : {}
  end

  # The values the field holds once the result is applied: a value of the result, else the form's own.
  def field_values(name)
    value = result[name].key?(:value) ? result[name][:value] : data[name]

    Array(value).compact_blank.to_set(&:to_s)
  end

  def relation_options(relation_field)
    relation_resolver(relation_field).options
  end

  # @return [Object, nil] what the field's options are built from, nil for options that are built on every request
  def relation_options_key(relation_field)
    relation_resolver(relation_field).options_key
  end

  # One per field, so that a list and its key come from the same relation, with whatever that read once.
  def relation_resolver(relation_field)
    relation_resolvers[relation_field[:name]] ||= get_relation_resolver(relation_field)
  end

  def relation_resolvers
    @relation_resolvers ||= {}
  end

  def ensure_field_value_int(field)
    return if field[:value].blank?

    field[:value] = field[:value].to_i
  end

  RELATION_CLASS_PREFIX = 'FormUpdater::Relation::'.freeze

  def get_relation_resolver(relation_field)
    relation_class = relation_class(relation_field)
    raise "Cannot resolve relation type #{relation_field[:relation]} (#{relation_field[:name]})." if relation_class.nil?

    relation_class.new(
      context:        context,
      current_user:   current_user,
      data:           data,
      filter_ids:     relation_field[:filter_ids],
      relation_scope: self.class.relation_scope,
    )
  end

  def relation_class(relation_field)
    self.class.relation_class(relation_field)
  end

  def result_initialize_field(name)
    result[name] ||= {}
  end

  # Attachments are copied into the upload cache of the form the request names, which has to be
  #   one the current user may add to.
  def authorize_form_upload_cache!
    Pundit.authorize(current_user, UploadCache.new(meta[:form_id]), :add?)
  rescue Pundit::NotAuthorizedError => e
    raise Exceptions::Forbidden, e.message
  end
end
