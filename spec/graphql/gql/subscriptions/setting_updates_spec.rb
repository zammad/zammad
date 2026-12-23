# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Subscriptions::SettingUpdates, authenticated_as: :user, type: :graphql do
  let(:mock_channel) { build_mock_channel }
  let(:subscription) do
    <<~QUERY
      subscription settingUpdates {
        settingUpdates {
          setting {
            name
            value
          }
        }
      }
    QUERY
  end

  before do
    gql.execute(subscription, context: { channel: mock_channel })
  end

  context 'with an admin allowed to see the setting' do
    let(:user) { create(:admin) }

    it 'sends the changed setting' do
      Setting.set('product_name', 'Updated Helpdesk')

      expect(mock_channel.mock_broadcasted_messages.last.dig(:result, 'data', 'settingUpdates', 'setting'))
        .to eq('name' => 'product_name', 'value' => 'Updated Helpdesk')
    end

    it 'sends a setting the admin interface cannot edit yet, which its page lists as well' do
      Setting.set('product_logo', 'logo.png')

      expect(mock_channel.mock_broadcasted_messages.last.dig(:result, 'data', 'settingUpdates', 'setting'))
        .to eq('name' => 'product_logo', 'value' => 'logo.png')
    end

    it 'skips a setting the list leaves out' do
      setting = Setting.find_by(name: 'product_name')
      setting.update!(preferences: setting.preferences.merge(hidden: true))
      mock_channel.mock_broadcasted_messages.clear

      Setting.set('product_name', 'Updated Helpdesk')

      expect(mock_channel.mock_broadcasted_messages).to be_empty
    end
  end

  context 'with an admin lacking the permission of the setting' do
    let(:user) { create(:user, roles: [create(:role, permission_names: ['admin.user'])]) }

    it 'sends nothing' do
      Setting.set('product_name', 'Updated Helpdesk')

      expect(mock_channel.mock_broadcasted_messages).to be_empty
    end
  end
end
