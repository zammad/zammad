# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Organization::SearchIndex do
  describe '#search_index_attribute_lookup' do
    let(:organization) { create(:organization, sharing_mode: 'per_role', sharing_roles: [create(:role, :customer)]) }

    it 'has the mode, but neither the derived flag nor the selections' do
      expect(organization.search_index_attribute_lookup)
        .to include('sharing_mode' => 'per_role')
        .and not_include('shared', 'sharing_role_ids', 'sharing_member_ids')
    end
  end
end
