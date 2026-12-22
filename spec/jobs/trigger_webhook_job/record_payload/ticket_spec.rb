# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'jobs/trigger_webhook_job/record_payload/base_example'

RSpec.describe TriggerWebhookJob::RecordPayload::Ticket do
  it_behaves_like 'TriggerWebhookJob::RecordPayload backend', :ticket

  describe 'ticket sharing of the organization' do
    subject(:payload) { UserInfo.with_system_context { described_class.new(ticket).generate['organization'] } }

    let(:ticket) { create(:ticket, customer: create(:customer, organization:)) }

    {
      'none'       => false,
      'per_role'   => true,
      'per_member' => true,
      'everyone'   => true,
    }.each do |mode, shared|
      context "with the mode #{mode}" do
        let(:organization) { create(:organization, sharing_mode: mode) }

        it 'has the mode and the derived flag' do
          expect(payload).to include('sharing_mode' => mode, 'shared' => shared)
        end
      end
    end

    # As the preview of a webhook builds it, for an admin who receives the selections everywhere else.
    context 'with selected members, built for an admin of organizations' do
      subject(:payload) { UserInfo.with_user_id(create(:admin).id) { described_class.new(ticket).generate['organization'] } }

      let(:organization) { create(:organization, sharing_mode: 'per_member') }

      before { organization.update!(sharing_members: [ticket.customer]) }

      it 'has the mode and the flag, but no selection' do
        expect(payload)
          .to include('shared' => true, 'sharing_mode' => 'per_member')
          .and not_include('sharing_roles', 'sharing_role_ids', 'sharing_members', 'sharing_member_ids')
      end
    end
  end
end
