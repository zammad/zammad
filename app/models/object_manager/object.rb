# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class ObjectManager::Object
  attr_reader :object_name

  def initialize(object_name, skip_internal: false)
    @object_name   = object_name
    @skip_internal = skip_internal
  end

  def skip_internal?
    @skip_internal
  end

=begin

get user based list of used object attributes

  object = ObjectManager::Object.new('Ticket')
  attribute_list = object.attributes(user)

returns:

  [
    { name: 'api_key', display: 'API Key', tag: 'input', null: true, edit: true, maxlength: 32 },
    { name: 'api_ip_regexp', display: 'API IP RegExp', tag: 'input', null: true, edit: true },
    { name: 'api_ip_max', display: 'API IP Max', tag: 'input', null: true, edit: true },
  ]

=end

  def attributes(user, record = nil, data_only: true, skip_permission: false, act_as_customer: false)
    @attributes ||= begin
      elements = visible_elements(user, record, skip_permission:, act_as_customer:)

      data_only ? elements.map(&:data) : elements
    end
  end

  def visible_elements(user, record = nil, skip_permission: false, act_as_customer: false)
    attribute_records.filter_map do |attribute_record|
      element = element_class.new(
        user:            user,
        attribute:       attribute_record,
        record:          record,
        skip_permission: skip_permission,
        act_as_customer: act_as_customer,
      )

      element if element.visible?
    end
  end

  private

  def attribute_records
    @attribute_records ||= begin
      scope = ObjectManager::Attribute.where(
        object_lookup_id: object,
        active:           true,
        to_create:        false,
        to_delete:        false,
      )
      scope = scope.where(internal: false) if skip_internal?

      scope.reorder('position ASC, name ASC').to_a
    end
  end

  def object
    @object ||= ObjectLookup.by_name(object_name)
  end

  def element_class
    @element_class ||= ObjectManager::Element.for_object(object_name)
  end
end
