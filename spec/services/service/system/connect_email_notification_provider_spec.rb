# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::System::ConnectEmailNotificationProvider do
  subject(:service_result) { described_class.execute(provider: 'google', outbound:, auth:) }

  let(:outbound) do
    {
      adapter: 'smtp',
      options: { host: 'smtp.gmail.com', port: 465, ssl: true, ssl_verify: true, user: 'notifications@example.com', authentication: 'xoauth2' },
    }
  end
  let(:auth)         { { provider: 'google', type: 'XOAUTH2', access_token: 'new_token', refresh_token: 'refresh', created_at: Time.zone.now } }
  let(:probe_result) { { result: 'ok' } }
  let(:refusal)      { { result: 'invalid', message: 'smtp.office365.com: 554 5.2.252 SendAsDenied', message_human: nil } }
  let!(:sender)      { Setting.get('notification_sender') }

  before { allow(EmailHelper::Probe).to receive(:outbound).and_return(probe_result) }

  def stored_sender
    Setting.find_by(name: 'notification_sender').state_current['value']
  end

  it 'creates the active notification channel of the provider', :aggregate_failures do
    expect { service_result }.to change(Channel.in_area('Email::Notification'), :count).by(1)

    expect(service_result).to have_attributes(active: true, preferences: include(online_service_disable: true))
    expect(service_result.options[:outbound][:options]).to include(user: 'notifications@example.com', password: 'new_token')
    expect(service_result.options[:auth]).to include(provider: 'google', refresh_token: 'refresh')
    expect(Channel.in_area('Email::Notification').where(active: true)).to contain_exactly(service_result)
  end

  it 'verifies the mailbox with the sender in effect, without the BCC of the system', :aggregate_failures do
    expect { service_result }.not_to change { stored_sender }

    expect(EmailHelper::Probe).to have_received(:outbound).once.with(include(adapter: 'smtp'), sender, system_bcc: false, recipient: nil)
  end

  context 'when the mailbox may not send from the sender in effect' do
    before { allow(EmailHelper::Probe).to receive(:outbound).with(anything, sender, any_args).and_return(refusal) }

    it 'switches the sender to the mailbox address together with the delivery', :aggregate_failures do
      expect(service_result).to have_attributes(active: true)

      expect(EmailHelper::Probe).to have_received(:outbound).with(include(adapter: 'smtp'), 'notifications@example.com', system_bcc: false, recipient: nil)
      expect(stored_sender).to eq('#{config.product_name} <notifications@example.com>') # rubocop:disable Lint/InterpolationCheck
      expect(Setting.get('notification_sender')).to eq(%("#{Setting.get('product_name')}" <notifications@example.com>))
    end

    context 'when the sender cannot be switched' do
      before do
        allow(Setting).to receive(:set).and_call_original
        allow(Setting).to receive(:set).with('notification_sender', any_args).and_raise(ActiveRecord::RecordInvalid)
      end

      it 'leaves the current delivery in place', :aggregate_failures do
        active_ids = Channel.in_area('Email::Notification').where(active: true).ids

        expect { service_result }
          .to raise_error(ActiveRecord::RecordInvalid)
          .and not_change(Channel, :count)

        expect(Channel.in_area('Email::Notification').where(active: true).ids).to eq(active_ids)
      end
    end
  end

  context 'with a server that delivers to internal recipients only' do
    subject(:service_result) { described_class.execute(provider: 'microsoft365_hve', outbound:, auth: auth.merge(provider: 'microsoft365_hve'), test_address:) }

    let(:outbound)     { ExternalCredential::Microsoft365HVE.channel_options_outbound('hve@example.com') }
    let(:test_address) { ' agent@example.com ' }

    it 'sends the test mail to the internal recipient', :aggregate_failures do
      expect(service_result.options[:outbound]).to include(internal_only: true)

      expect(EmailHelper::Probe).to have_received(:outbound).with(anything, sender, system_bcc: false, recipient: 'agent@example.com')
    end

    context 'when the HVE account may not send from the sender in effect' do
      before { allow(EmailHelper::Probe).to receive(:outbound).with(anything, sender, any_args).and_return(refusal) }

      it 'sends the second test mail to the internal recipient too', :aggregate_failures do
        service_result

        expect(EmailHelper::Probe).to have_received(:outbound).with(anything, 'hve@example.com', system_bcc: false, recipient: 'agent@example.com')
        expect(Setting.get('notification_sender')).to end_with('<hve@example.com>')
      end
    end

    it 'keeps the setup apart from a Microsoft 365 mailbox' do
      microsoft365 = create(:email_notification_channel, active: false, options: { outbound: { adapter: 'smtp', options: {} }, auth: { provider: 'microsoft365' } })

      expect(service_result).not_to eq(microsoft365)
    end

    context 'with an invalid recipient' do
      let(:test_address) { 'agent' }

      it 'refuses before sending', :aggregate_failures do
        expect { service_result }.to raise_error(Exceptions::UnprocessableContent, 'Please enter a valid email address.')
        expect(EmailHelper::Probe).not_to have_received(:outbound)
      end
    end
  end

  context 'with a shared mailbox' do
    let(:outbound) do
      { adapter: 'microsoft_graph_outbound', options: { user: 'delegate@example.com', shared_mailbox: 'shared@example.com' } }
    end

    before { allow(EmailHelper::Probe).to receive(:outbound).with(anything, sender, any_args).and_return(refusal) }

    it 'switches the sender to the address of the shared mailbox', :aggregate_failures do
      described_class.execute(provider: 'microsoft_graph', outbound:, auth: auth.merge(provider: 'microsoft_graph'))

      expect(EmailHelper::Probe).to have_received(:outbound).with(anything, 'shared@example.com', system_bcc: false, recipient: nil)
      expect(Setting.get('notification_sender')).to end_with('<shared@example.com>')
    end
  end

  context 'when the provider was connected before' do
    let!(:existing) { create(:email_notification_channel, :google, active: false) }

    it 'updates that channel', :aggregate_failures do
      expect { service_result }.not_to change(Channel, :count)

      expect(existing.reload).to have_attributes(active: true)
      expect(existing.options[:auth][:access_token]).to eq('new_token')
    end
  end

  context 'when the mailbox may not send' do
    let(:probe_result) { { result: 'invalid', message: 'smtp.gmail.com: 535 denied', message_human: 'Authentication failed.' } }

    it 'leaves the current delivery in place', :aggregate_failures do
      active_ids = Channel.in_area('Email::Notification').where(active: true).ids

      expect { service_result }.to raise_error(Exceptions::UnprocessableContent, 'Authentication failed. (smtp.gmail.com: 535 denied)')

      expect(Channel.in_area('Email::Notification').where(active: true).ids).to eq(active_ids)
      expect(Channel.in_area('Email::Notification').count).to eq(2)
      expect(Setting.get('notification_sender')).to eq(sender)
    end
  end

  context 'when the mailbox may not send for a reason without a summary' do
    let(:probe_result) { { result: 'invalid', message: "smtp.gmail.com: 550 denied\n", message_human: nil } }

    it 'names the reply of the server' do
      expect { service_result }.to raise_error(Exceptions::UnprocessableContent, 'smtp.gmail.com: 550 denied')
    end
  end

  context 'when running as online service' do
    before { Setting.set('system_online_service', true) }

    it 'refuses' do
      expect { service_result }.to raise_error(Exceptions::Forbidden)
    end
  end
end
