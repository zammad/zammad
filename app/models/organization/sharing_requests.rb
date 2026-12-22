# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# How the REST API and the CSV import take the ticket sharing, the `shared` flag of older clients included.
module Organization::SharingRequests
  extend ActiveSupport::Concern

  # Everything a client sends or receives of the ticket sharing, the derived `shared` flag included.
  SHARING_ATTRIBUTES = %w[shared sharing_mode sharing_role_ids sharing_member_ids sharing_roles sharing_members].freeze

  class_methods do
    # What a request writes of the ticket sharing, without what equals the stored values. The mode wins over the
    #   `shared` flag of older clients, which sets `everyone` or `none`, and so drops a selection.
    def sharing_changes(organization, data)
      data    = data.to_h.stringify_keys
      mode    = data['sharing_mode'].presence || flag_sharing_mode(data)
      changes = mode.nil? || mode == organization.sharing_mode ? {} : { 'sharing_mode' => mode }

      %w[sharing_role_ids sharing_member_ids].each_with_object(changes) do |key, result|
        next if !data.key?(key)

        ids = sharing_selection_ids(data, key)
        result[key] = ids if ids.map(&:to_i).sort != organization.public_send(key).sort
      end
    end

    private

    def flag_sharing_mode(data)
      shared = ActiveModel::Type::Boolean.new.cast(data['shared'])
      return if shared.nil?

      shared ? 'everyone' : 'none'
    end

    def sharing_selection_ids(data, key)
      ids = Array(data[key]).compact_blank
      return ids if ids.all? { |id| id.is_a?(String) || id.is_a?(Integer) }

      raise Exceptions::UnprocessableContent, "Invalid value for param '#{key}': #{data[key].inspect}"
    end
  end

  # The `shared` flag of older clients and of templates, derived from the mode.
  def shared?
    sharing_mode != 'none'
  end
  alias shared shared?
end
