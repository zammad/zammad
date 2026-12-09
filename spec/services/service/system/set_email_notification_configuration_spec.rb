# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::System::SetEmailNotificationConfiguration do
  subject(:service_result) { described_class.execute(adapter:, new_configuration:) }

  context 'when adapter is sendmail' do
    let(:adapter)           { 'sendmail' }
    let(:new_configuration) { nil }

    before do
      channel_by_adapter('sendmail').update!(active: false)
      channel_by_adapter('smtp').update!(active: true)

      service_result
    end

    it 'sets smtp to inactive' do
      expect(channel_by_adapter('smtp'))
        .to have_attributes(
          active: false
        )
    end

    it 'sets sendmail to active' do
      expect(channel_by_adapter('sendmail'))
        .to have_attributes(
          active:       true,
          status_out:   'ok',
          last_log_out: nil
        )
    end
  end

  context 'when adapter is smtp' do
    before { service_result }

    let(:adapter) { 'smtp' }

    let(:new_configuration) do
      {
        adapter:    'smtp',
        host:       'smtp.example.com',
        port:       25,
        ssl:        true,
        user:       'some@example.com',
        password:   'password',
        ssl_verify: false,
      }
    end

    it 'sets smtp to active and updates configuration' do
      expect(channel_by_adapter('smtp'))
        .to have_attributes(
          active:       true,
          status_out:   'ok',
          last_log_out: nil,
          options:      include(
            outbound: include(
              adapter: 'smtp',
              options: include(
                host:       'smtp.example.com',
                port:       25,
                ssl:        true,
                user:       'some@example.com',
                password:   'password',
                ssl_verify: false,
              )
            )
          )
        )
    end

    it 'sets sendmail to inactive' do
      expect(channel_by_adapter('sendmail'))
        .to have_attributes(
          active: false
        )
    end

    context 'when a channel signed in at a provider exists' do
      let(:google_channel) { create(:email_notification_channel, :google, active: true) }

      before do
        google_channel
        described_class.execute(adapter:, new_configuration:)
      end

      it 'deactivates it and keeps its setup', :aggregate_failures do
        expect(google_channel.reload).to have_attributes(active: false)
        expect(google_channel.options[:outbound][:options][:host]).to eq('smtp.gmail.com')
        expect(google_channel.options[:auth][:refresh_token]).to eq('refresh_token')
      end
    end

    it 'saves the sender as not internal-only' do
      expect(channel_by_adapter('smtp').options.dig(:outbound, :internal_only)).to be(false)
    end

    context 'when the sender is internal-only' do
      subject(:service_result) { described_class.execute(adapter:, new_configuration:, internal_only: true) }

      it 'saves the sender as internal-only' do
        expect(channel_by_adapter('smtp').options.dig(:outbound, :internal_only)).to be(true)
      end

      it 'clears the flag on the next save without it' do
        described_class.execute(adapter:, new_configuration:)

        expect(channel_by_adapter('smtp').options.dig(:outbound, :internal_only)).to be(false)
      end
    end
  end

  def channel_by_adapter(adapter)
    Channel
      .where(area: 'Email::Notification')
      .to_a
      .find { it.options.dig(:outbound, :adapter) == adapter && it.options[:auth].blank? }
  end
end
