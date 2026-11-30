# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe OrganizationsUsersUniqueIndex, db_strategy: :reset, type: :db_migration do
  let(:user)         { create(:user) }
  let(:organization) { create(:organization) }

  def add_pair(user, organization)
    ActiveRecord::Base.connection.execute(
      "INSERT INTO organizations_users (user_id, organization_id) VALUES (#{user.id}, #{organization.id})"
    )
  end

  def pair_count(user, organization)
    ActiveRecord::Base.connection.select_value(
      "SELECT COUNT(*) FROM organizations_users WHERE user_id = #{user.id} AND organization_id = #{organization.id}"
    )
  end

  it 'is part of the base schema' do
    add_pair(user, organization)

    expect { add_pair(user, organization) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  context 'when the system is upgraded' do
    before do
      remove_index :organizations_users, %i[user_id organization_id]
      add_index :organizations_users, [:user_id]
    end

    it 'adds the unique index and drops the redundant single-column index' do
      expect { migrate }
        .to change { index_exists?(:organizations_users, %i[user_id organization_id], unique: true) }.to(true)
        .and change { index_exists?(:organizations_users, [:user_id]) }.to(false)
        .and not_change { index_exists?(:organizations_users, [:organization_id]) }.from(true)
    end

    it 'rejects a second row for an existing pair' do
      add_pair(user, organization)
      migrate

      expect { add_pair(user, organization) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    context 'when the system was moved from MySQL with pgloader' do
      before do
        remove_index :organizations_users, name: 'index_organizations_users_on_user_id'
        add_index :organizations_users, [:user_id], name: 'idx_16842_index_organizations_users_on_user_id'
      end

      it 'drops the single-column index under its pgloader name' do
        expect { migrate }
          .to change { index_exists?(:organizations_users, [:user_id]) }.to(false)
      end
    end

    context 'when pairs are stored more than once' do
      let(:other_organization) { create(:organization) }
      let(:other_user)         { create(:user, :with_org, organizations: [organization]) }

      before do
        2.times { add_pair(user, organization) }
        3.times { add_pair(user, other_organization) }
        other_user
      end

      it 'keeps one row of each pair' do
        expect { migrate }
          .to change { pair_count(user, organization) }.from(2).to(1)
          .and change { pair_count(user, other_organization) }.from(3).to(1)
          .and not_change { pair_count(other_user, organization) }.from(1)
      end

      it 'keeps the user in the organizations' do
        migrate

        expect(user.reload.organizations).to contain_exactly(organization, other_organization)
      end

      it 'does not touch the user' do
        expect { migrate }.not_to change { user.reload.updated_at }
      end
    end
  end
end
