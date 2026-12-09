# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'models/concerns/has_audit_logs_examples'

RSpec.describe Channel, type: :model do
  it_behaves_like 'HasAuditLogs', update_attribute: 'active', update_value: false, name_attribute: 'area'

  describe 'sensitive values masking' do
    subject(:channel) do
      create(:channel, area: 'Facebook::Account', options: {
               adapter: 'facebook',
               auth:    { access_token: 'user-token' },
               pages:   [
                 { id: '1', name: 'Page 1', access_token: 'page-1-token' },
                 { id: '2', name: 'Page 2', access_token: 'page-2-token' },
               ],
             })
    end

    let(:masked_pages) do
      [
        { 'id' => '1', 'name' => 'Page 1', 'access_token' => SensitiveParamsHelper::SENSITIVE_MASK },
        { 'id' => '2', 'name' => 'Page 2', 'access_token' => SensitiveParamsHelper::SENSITIVE_MASK },
      ]
    end

    before do
      Setting.set('system_init_done', true)
    end

    it 'masks the Facebook page access tokens in audit log snapshots' do
      expect(AuditLog.find_by(auditable: channel, action_type: 'create').value_to.dig('options', 'pages'))
        .to eq(masked_pages)
    end

    it 'masks the Facebook page access tokens in both snapshots of an update' do
      channel.update!(options: channel.options.merge('sync' => { 'pages' => {} }))

      expect(AuditLog.find_by(auditable: channel, action_type: 'update')).to have_attributes(
        value_from: include('options' => include('pages' => masked_pages)),
        value_to:   include('options' => include('pages' => masked_pages)),
      )
    end

    it 'masks the Facebook page access tokens in assets' do
      expect(channel.assets({}).dig(:Channel, channel.id, 'options', 'pages')).to eq(masked_pages)
    end

    it 'does not modify the channel options' do
      expect { channel.assets({}) }.not_to change { channel.options.to_json }
    end
  end

  describe '#deliver' do
    let(:channel) { create(:email_notification_channel, :google) }
    let(:driver)  { instance_double(Channel::Driver::Smtp, deliver: true) }

    before do
      allow(Channel::Driver::Smtp).to receive(:new).and_return(driver)
      allow(ExternalCredential).to receive(:refresh_token).and_return(channel.options[:auth].merge(access_token: 'renewed'))
    end

    it 'renews the token of a notification channel inside a web request', :aggregate_failures do
      ApplicationHandleInfo.use('application_server') { channel.deliver({}, true) }

      expect(driver).to have_received(:deliver).with(include('password' => 'renewed'), {}, true)
      expect(channel.reload.options[:auth][:access_token]).to eq('renewed')
    end

    it 'renews the token of a notification channel inside a background job', :aggregate_failures do
      ApplicationHandleInfo.use('scheduler') { channel.deliver({}, true) }

      expect(driver).to have_received(:deliver).with(include('password' => 'renewed'), {}, true)
      expect(channel.reload.options[:auth][:access_token]).to eq('renewed')
    end

    it 'reports a sign-in that cannot be renewed on the channel', :aggregate_failures do
      allow(ExternalCredential).to receive(:refresh_token).and_raise('invalid_grant')

      expect { channel.deliver({}, true) }.to raise_error(Channel::DeliveryError)
      expect(channel.reload).to have_attributes(status_out: 'error', last_log_out: include('invalid_grant'))
    end

    context 'when an admin signed in to another mailbox meanwhile' do
      before do
        described_class.find(channel.id).tap do |signed_in_elsewhere|
          signed_in_elsewhere.options[:outbound][:options].merge!(user: 'other@example.com', password: 'of the other mailbox')
          signed_in_elsewhere.options[:auth].merge!(access_token: 'of the other mailbox', refresh_token: 'of the other mailbox')
          signed_in_elsewhere.save!
        end

        allow(ExternalCredential).to receive(:refresh_token) { |_provider, auth| auth }
      end

      it 'sends through that mailbox and keeps it', :aggregate_failures do
        channel.deliver({}, true)

        expect(driver).to have_received(:deliver).with(include('user' => 'other@example.com', 'password' => 'of the other mailbox'), {}, true)
        expect(channel.reload.options[:outbound][:options]).to include(user: 'other@example.com', password: 'of the other mailbox')
        expect(channel.options[:auth]).to include(refresh_token: 'of the other mailbox')
      end
    end
  end

  describe '.fetch' do

    describe '#refresh_xoauth2! fails' do

      let(:channel) { create(:channel, area: 'SomeXOAUTH2::Account', options: { adapter: 'DummyXOAUTH2', auth: { type: 'XOAUTH2' } }) }

      before do
        allow(ExternalCredential).to receive(:refresh_token).and_raise(RuntimeError)
      end

      it 'changes Channel status to error' do
        expect { described_class.fetch }.to change { channel.reload.status_in }.to('error')
      end
    end

    context 'when one adapter fetch fails' do

      let(:failing_adapter_class) do
        Class.new(Channel::Driver::Null) do
          def fetchable?(...)
            true
          end

          def fetch(...)
            raise 'some error'
          end
        end
      end

      let(:dummy_adapter_class) do
        Class.new(Channel::Driver::Null) do
          def fetchable?(...)
            true
          end
        end
      end

      let(:failing_channel) do
        create(:email_channel, inbound: {
                 adapter: 'failing',
                 options: {}
               })
      end

      let(:other_channel) do
        create(:email_channel, inbound: {
                 adapter: 'dummy',
                 options: {}
               })
      end

      before do
        allow(described_class).to receive(:driver_class).with('dummy').and_return(dummy_adapter_class)
        allow(described_class).to receive(:driver_class).with('failing').and_return(failing_adapter_class)

        failing_channel
        other_channel
      end

      it 'adds error flag to the failing Channel' do
        expect { described_class.fetch }.to change { failing_channel.reload.preferences[:last_fetch] }.and change { failing_channel.reload.status_in }.to('error')
      end

      it 'fetches others anyway' do
        expect { described_class.fetch }.to change { other_channel.reload.preferences[:last_fetch] }.and change { other_channel.reload.status_in }.to('ok')
      end
    end
  end

  describe '.fetch_async', performs_jobs: true do
    let(:channel)              { create(:email_channel) }
    let(:channel_inactive)     { create(:email_channel, active: false) }
    let(:channel_notification) { create(:email_notification_channel) }

    before do
      channel
      channel_inactive
      channel_notification
    end

    it 'enqueues fetch jobs for active email channels only' do
      expect { described_class.fetch_async }
        .to have_enqueued_job(ChannelFetchJob).once
    end

    it 'enqueues fetch jobs for channels not fetched recently' do
      channel.preferences[:last_fetch] = 1.hour.ago
      channel.save!

      expect { described_class.fetch_async }
        .to have_enqueued_job(ChannelFetchJob).once
    end

    it 'makes sure same channel is not enqueued twice' do
      described_class.fetch_async

      travel 1.hour

      described_class.fetch_async

      expect(ChannelFetchJob).to have_been_enqueued.exactly(:once)
    end
  end

  context 'when authentication type is XOAUTH2' do

    shared_examples 'common XOAUTH2' do

      context 'when token refresh fails' do

        let(:exception) { DummyExternalCredentialsBackendError.new('something unexpected happened here') }

        before do
          stub_const('DummyExternalCredentialsBackendError', Class.new(StandardError))

          allow(ExternalCredential).to receive(:refresh_token).and_raise(exception)
        end

        it 'raises RuntimeError' do
          expect { channel.refresh_xoauth2! }.to raise_exception(RuntimeError, %r{#{exception.message}})
        end
      end

      context 'when token refresh succeeds' do
        before do
          Setting.set('system_init_done', true)

          allow(ExternalCredential).to receive(:refresh_token).and_return(channel.options[:auth].merge(access_token: 'S3CR3T', created_at: Time.zone.now))
        end

        it 'does not create an audit log entry' do
          expect { channel.refresh_xoauth2!(force: true) }.not_to change(AuditLog.where(auditable: channel), :count)
        end
      end

      context 'when several processes renew the token at once' do
        it 'locks the channel before it asks the provider' do
          steps = []

          allow(ExternalCredential).to receive(:refresh_token) do |_provider, auth|
            steps << :token_request
            auth
          end

          row_lock = ->(*, payload) { steps << :row_lock if payload[:sql].match?(%r{FROM "channels" .* FOR UPDATE}) }

          ActiveSupport::Notifications.subscribed(row_lock, 'sql.active_record') { channel.refresh_xoauth2!(force: true) }

          expect(steps).to eq(%i[row_lock token_request])
        end

        context 'when another process stored a new token meanwhile' do
          before do
            described_class.find(channel.id).tap do |renewed_elsewhere|
              renewed_elsewhere.options[:auth].merge!(access_token: 'renewed elsewhere', refresh_token: 'rotated', created_at: Time.zone.now)
              renewed_elsewhere.save!
            end
          end

          # No token request is stubbed: the stored token is fresh, so asking the provider again would fail the example.
          it 'continues with that token', :aggregate_failures do
            channel.refresh_xoauth2!(force: true)

            expect(channel.options[:auth]).to include(access_token: 'renewed elsewhere', refresh_token: 'rotated')
            expect(channel.options[:outbound][:options][:password]).to eq('renewed elsewhere')
            expect(channel.reload.options[:auth]).to include(refresh_token: 'rotated')
          end
        end

        context 'when the secret of the app was replaced meanwhile' do
          before do
            described_class.find(channel.id).tap do |updated_elsewhere|
              updated_elsewhere.options[:auth][:client_secret] = 'replaced'
              updated_elsewhere.save!
            end

            allow(ExternalCredential).to receive(:refresh_token) { |_provider, auth| auth.merge(access_token: 'renewed', created_at: Time.zone.now) }
          end

          it 'renews with the new secret and keeps it', :aggregate_failures do
            channel.refresh_xoauth2!(force: true)

            expect(ExternalCredential).to have_received(:refresh_token).with(anything, include(client_secret: 'replaced'))
            expect(channel.reload.options[:auth]).to include(client_secret: 'replaced', access_token: 'renewed')
          end
        end

        context 'when an admin signed in to another mailbox meanwhile' do
          before do
            described_class.find(channel.id).tap do |signed_in_elsewhere|
              signed_in_elsewhere.options[:inbound][:options][:user]  = 'other@example.com'
              signed_in_elsewhere.options[:outbound][:options][:user] = 'other@example.com'
              signed_in_elsewhere.options[:auth].merge!(refresh_token: 'of the other mailbox', created_at: Time.zone.now)
              signed_in_elsewhere.save!
            end
          end

          it 'keeps the mailbox together with its token', :aggregate_failures do
            channel.refresh_xoauth2!(force: true)

            expect(channel.options[:inbound][:options]).to include(user: 'other@example.com')
            expect(channel.reload.options).to include(
              inbound:  include(options: include(user: 'other@example.com')),
              outbound: include(options: include(user: 'other@example.com')),
              auth:     include(refresh_token: 'of the other mailbox'),
            )
          end
        end
      end

      context 'when non-XOAUTH2 channels are present' do

        let!(:email_address) { create(:email_address, channel: create(:channel, area: 'Some::Other')) }

        before do
          # XOAUTH2 channels refresh their tokens on initialization
          allow(ExternalCredential).to receive(:refresh_token).and_return({
                                                                            access_token: 'S3CR3T'
                                                                          })

          channel
        end

        it "doesn't remove email address assignments" do
          expect { described_class.where(area: channel.area).find_each { nil } }.not_to change { email_address.reload.channel_id }
        end
      end
    end

    context 'when provider is Google' do
      it_behaves_like 'common XOAUTH2' do
        let(:channel) { create(:google_channel) }
      end
    end

    context 'when provider is Microsoft365' do
      it_behaves_like 'common XOAUTH2' do
        let(:channel) { create(:microsoft365_channel) }
      end
    end
  end

  describe 'validations' do
    it 'validates email account uniqueness' do
      expect_any_instance_of(Validations::ChannelEmailAccountUniquenessValidator)
        .to receive(:validate).once

      create(:email_channel)
    end
  end
end
