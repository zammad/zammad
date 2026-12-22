# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Organization
  module Assets
    extend ActiveSupport::Concern

=begin

get all assets / related models for this organization

  organization = Organization.find(123)
  result = organization.assets(assets_if_exists)

returns

  result = {
    :organizations => {
      123  => organization_model_123,
      1234 => organization_model_1234,
    }
  }

=end

    def assets(data)

      app_model_organization = Organization.to_app_model

      if !data[ app_model_organization ]
        data[ app_model_organization ] = {}
      end
      return data if data[ app_model_organization ][ id ]

      local_attributes = attributes_with_association_ids

      # set temp. current attributes to assets pool to prevent
      # loops, will be updated with lookup attributes later
      data[ app_model_organization ][ id ] = local_attributes

      # support primary and secodary members, only set the key when there is something to set
      member_ids = Array(local_attributes['member_ids']) | Array(local_attributes['secondary_member_ids'])

      app_model_user = User.to_app_model
      if member_ids.present?

        # only provide assets for the first 10 organization users
        # rest will be loaded optionally by the frontend
        local_attributes['member_ids'] = member_ids.sort
        local_attributes['member_ids'][0, 10].each do |local_user_id|
          next if data[ app_model_user ] && data[ app_model_user ][ local_user_id ]

          user = User.lookup(id: local_user_id)
          next if !user

          data = user.assets(data)
        end
      end

      data[ app_model_organization ][ id ] = local_attributes

      if !data[ app_model_user ]
        data[ app_model_user ] = {}
      end
      data
    end

    class_methods do
      # The ticket sharing goes by the permission, not by the assets level: an admin may lack it.
      def sharing_attributes_visible?
        UserInfo.assets.agent? && UserInfo.assets.user&.permissions?('admin.organization')
      end

      # Reads the ticket sharing of many organizations at once, for the attributes of a list. The role names of
      #   an expanded list are read by the generic attributes_with_association_names, whoever views it.
      def preload_sharing_selections(organizations, role_names: false)
        ActiveRecord::Associations::Preloader.new(records: organizations, associations: :sharing_roles).call if role_names
        return if !sharing_attributes_visible?

        per_member = organizations.select { |organization| organization.sharing_mode == 'per_member' }

        ActiveRecord::Associations::Preloader.new(records: per_member, associations: :organizations_sharing_members).call
      end
    end

    def filter_unauthorized_attributes(attributes)
      return super.slice('id', 'name', 'active') if !UserInfo.assets.agent?

      attributes = super
      return attributes if self.class.sharing_attributes_visible?

      attributes.except(*Organization::SHARING_ATTRIBUTES)
    end

    private

    # Read only where it is shown, and only in the mode that keeps a selection. The join rows of
    #   the selection (the middle association Rails builds for it) are what a list preloads.
    def visible_sharing_member_ids
      return [] if sharing_mode != 'per_member' || !self.class.sharing_attributes_visible?

      join_rows = association(:organizations_sharing_members)
      join_rows.loaded? ? join_rows.target.map(&:user_id) : sharing_member_ids
    end
  end
end
