# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# What a REST or CSV request changes of an organization's ticket sharing, see Organization.sharing_changes. Clients
#   send back what they read, so without the permission an unchanged value is ignored instead of rejected; GraphQL
#   rejects any sharing key.
class Service::Organization::SharingChanges < Service::Base
  requires_current_user!

  attr_reader :organization, :data

  def initialize(organization:, data:)
    @organization = organization
    @data         = data.to_h.stringify_keys
  end

  def execute
    changes = ::Organization.sharing_changes(organization, data)
    return changes if current_user.permissions?('admin.organization')
    return {} if changes.empty? || flag_read_back?(changes)

    raise Exceptions::Forbidden, __('Ticket sharing can only be changed by users with the admin.organization permission.')
  end

  private

  # `shared: true` alone on a mode that shares with selected members only equals the flag the client read.
  def flag_read_back?(changes)
    changes.keys == ['sharing_mode'] && data['sharing_mode'].blank? &&
      ActiveModel::Type::Boolean.new.cast(data['shared']) == organization.shared?
  end
end
