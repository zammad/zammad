# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Setting::List do
  subject(:service) { described_class.with_current_user(user) }

  let(:user) { create(:admin) }
  let(:area) { 'Spec::Area' }

  def names(**)
    service.execute(area:, **).map(&:name)
  end

  def create_setting(name, **preferences)
    create(:setting, name:, area:, preferences: { permission: ['admin.branding'], **preferences })
  end

  it 'lists the settings of the area by priority, then by creation' do
    create_setting('spec_third', prio: 2)
    create_setting('spec_first', prio: 1)
    create_setting('spec_second', prio: 1)

    expect(names).to eq(%w[spec_first spec_second spec_third])
  end

  it 'lists the settings of every area without an area' do
    create_setting('spec_setting')

    expect(service.execute.map(&:name)).to include('spec_setting', 'product_name')
  end

  it 'leaves out hidden and disabled settings' do
    create_setting('spec_hidden', hidden: true)
    create_setting('spec_disabled', disabled: true)
    create_setting('spec_visible')

    expect(names).to eq(%w[spec_visible])
  end

  context 'with a setting disabled for the online service' do
    before { create_setting('spec_on_premise', online_service_disable: true) }

    it 'lists it on premise' do
      expect(names).to eq(%w[spec_on_premise])
    end

    it 'leaves it out in the online service' do
      Setting.set('system_online_service', true)

      expect(names).to be_empty
    end
  end

  context 'with a user lacking the permission of a setting' do
    let(:user) { create(:user, roles: [create(:role, permission_names: ['admin.branding'])]) }

    it 'lists only the settings the user may see' do
      create_setting('spec_branding')
      create(:setting, name: 'spec_security', area:, preferences: { permission: ['admin.security'] })

      expect(names).to eq(%w[spec_branding])
    end
  end

  it 'leaves out protected settings' do
    create_setting('spec_protected', protected: true)

    expect(names).to be_empty
  end

  it 'requires a current user' do
    expect { described_class.execute(area:) }.to raise_error(RuntimeError, %r{Current user is required})
  end
end
