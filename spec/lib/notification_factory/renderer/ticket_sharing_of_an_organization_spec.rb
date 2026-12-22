# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe NotificationFactory::Renderer, 'ticket sharing of an organization' do
  subject(:rendered) do
    build(:notification_factory_renderer, template:, objects: { ticket: create(:ticket, customer: create(:customer, organization:)) }, escape: false).render
  end

  let(:organization) { create(:organization, sharing_mode: 'none') }

  context 'with the flag and the mode' do
    let(:template) { '#{ticket.organization.shared} #{ticket.organization.sharing_mode}' } # rubocop:disable Lint/InterpolationCheck

    {
      'none'       => 'false none',
      'per_role'   => 'true per_role',
      'per_member' => 'true per_member',
      'everyone'   => 'true everyone',
    }.each do |mode, expected|
      context "with the mode #{mode}" do
        let(:organization) { create(:organization, sharing_mode: mode) }

        it 'prints them' do
          expect(rendered).to eq(expected)
        end
      end
    end
  end

  context 'with the selected members' do
    let(:organization) { create(:organization, sharing_mode: 'per_member') }
    let(:member)       { create(:customer, organization:, firstname: 'Selected', email: 'selected-member@example.com') }
    let(:template)     { '#{ticket.organization.sharing_members.first.email} #{ticket.organization.sharing_member_ids}' } # rubocop:disable Lint/InterpolationCheck

    before { organization.update!(sharing_members: [member]) }

    it 'refuses them' do
      expect(rendered).to eq('#{ticket.organization.sharing_members / not allowed} #{ticket.organization.sharing_member_ids / not allowed}')
    end
  end
end
