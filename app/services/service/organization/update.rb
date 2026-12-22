# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::Organization::Update < Service::Base
  SHARING_ATTRIBUTES = %w[sharing_mode sharing_role_ids sharing_member_ids].freeze

  requires_current_user!

  attr_reader :organization, :organization_data

  def initialize(organization:, organization_data:)
    @organization      = organization
    @organization_data = organization_data.to_h.stringify_keys
  end

  def execute
    authorize_sharing!

    organization.with_lock do
      organization.update!(organization_data)
    end

    organization
  end

  private

  # Rejected rather than dropped, so that a caller does not take the request for saved.
  def authorize_sharing!
    return if organization_data.keys.none? { |key| SHARING_ATTRIBUTES.include?(key) }
    return if current_user.permissions?('admin.organization')

    raise Exceptions::Forbidden, __('Ticket sharing can only be changed by users with the admin.organization permission.')
  end
end
