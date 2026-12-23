# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Setting::Update do
  subject(:service) { described_class.with_current_user(user) }

  let(:user) { create(:admin) }

  it 'saves a plain value as it is sent' do
    service.execute(name: 'product_name', value: 'Updated Helpdesk')

    expect(Setting.get('product_name')).to eq('Updated Helpdesk')
  end

  it 'returns the updated setting' do
    expect(service.execute(name: 'product_name', value: 'Updated Helpdesk'))
      .to have_attributes(name: 'product_name', state_current: include('value' => 'Updated Helpdesk'))
  end

  context 'with a setting without a form definition' do
    let(:value) { { 'endpoint' => 'https://example.com/graphql', 'api_token' => 'secret' } }

    it 'saves the whole value' do
      service.execute(name: 'github_config', value:)

      expect(Setting.get('github_config')).to eq(value)
    end

    it 'replaces the stored value instead of merging it' do
      Setting.set('github_config', value)

      service.execute(name: 'github_config', value: { 'endpoint' => 'https://example.com/graphql' })

      expect(Setting.get('github_config')).to eq('endpoint' => 'https://example.com/graphql')
    end
  end

  context 'with a masked sensitive part' do
    before { Setting.set('github_config', { 'endpoint' => 'https://example.com/graphql', 'api_token' => 'secret' }) }

    it 'keeps the stored secret' do
      service.execute(name: 'github_config', value: { 'endpoint' => 'https://example.org/graphql', 'api_token' => SensitiveParamsHelper::SENSITIVE_MASK })

      expect(Setting.get('github_config')).to eq('endpoint' => 'https://example.org/graphql', 'api_token' => 'secret')
    end
  end

  context 'with a user lacking the permission of the setting' do
    let(:user) { create(:user, roles: [create(:role, permission_names: ['admin.user'])]) }

    it 'refuses the update' do
      expect { service.execute(name: 'product_name', value: 'Updated Helpdesk') }
        .to raise_error(Pundit::NotAuthorizedError)
        .and not_change { Setting.get('product_name') }
    end
  end

  context 'with a protected setting' do
    it 'refuses the update' do
      expect { service.execute(name: 'application_secret', value: 'changed') }
        .to raise_error(Pundit::NotAuthorizedError)
    end
  end

  context 'with a setting the online service manages' do
    before { Setting.set('system_online_service', true) }

    it 'refuses the update' do
      expect { service.execute(name: 'fqdn', value: 'example.com') }
        .to raise_error(Exceptions::Forbidden)
        .and not_change { Setting.get('fqdn') }
    end
  end

  context 'with an unknown setting' do
    it 'raises an error' do
      expect { service.execute(name: 'unknown_setting', value: 'value') }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  context 'without a current user' do
    it 'raises an error' do
      expect { described_class.execute(name: 'product_name', value: 'Updated Helpdesk') }.to raise_error(RuntimeError, %r{Current user is required})
    end
  end
end
