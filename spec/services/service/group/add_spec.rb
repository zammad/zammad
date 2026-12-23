# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Group::Add do
  before { UserInfo.current_user_id = create(:admin).id }

  it 'creates the group' do
    group = described_class.new(data: { name: 'Support' }).execute

    expect(group).to have_attributes(name: 'Support')
  end

  it 'passes the create screen to the core workflow validation' do
    service = described_class.new(data: { name: 'Support' })

    expect(service.send(:prepare, { name: 'Support' })).to include(screen: 'create')
  end
end
