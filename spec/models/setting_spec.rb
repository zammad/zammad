# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'models/concerns/has_audit_logs_examples'

RSpec.describe Setting, type: :model do
  subject(:setting) { create(:setting) }

  it_behaves_like 'HasAuditLogs', update_attribute: 'title', update_value: 'Some updated title'

  describe 'audit log masking of sensitive settings' do
    let(:audit_log) { AuditLog.find_by(auditable_type: 'Setting', auditable_id: setting.id, action_type: 'update') }

    before do
      described_class.set('system_init_done', true)
    end

    context 'when the setting name is sensitive' do
      subject(:setting) { create(:setting, name: 'some_secret_setting', state_current: { value: 'initial value' }) }

      it 'masks the values in the snapshots' do
        setting.update!(state_current: { value: 'updated value' })

        expect(audit_log).to have_attributes(
          value_from: include('state_current' => include('value' => SensitiveParamsHelper::SENSITIVE_MASK)),
          value_to:   include('state_current' => include('value' => SensitiveParamsHelper::SENSITIVE_MASK)),
        )
      end
    end

    context 'when the setting name is not sensitive' do
      subject(:setting) { create(:setting, name: 'some_regular_setting', state_current: { value: 'initial value' }) }

      it 'keeps the values in the snapshots' do
        setting.update!(state_current: { value: 'updated value' })

        expect(audit_log).to have_attributes(
          value_from: include('state_current' => include('value' => 'initial value')),
          value_to:   include('state_current' => include('value' => 'updated value')),
        )
      end
    end
  end

  describe '.get' do
    context 'when given a valid Setting#name' do
      it 'returns #state_current[:value]' do
        expect { setting.update(state_current: { value: 'foo' }) }
          .to change { described_class.get(setting.name) }.to('foo')
      end
    end

    context 'when interpolated value was set and cache is still valid' do
      it 'stores interpolated value' do
        create(:setting, name: 'broadcast_test', state: 'test')
        described_class.send(:load) # prewarm cache

        described_class.set('broadcast_test', 'test #{config.fqdn}') # rubocop:disable Lint/InterpolationCheck

        expect(described_class.get('broadcast_test'))
          .to eq("test #{described_class.get('fqdn')}")
      end
    end

    context 'when the value refers to a setting that is not sent to the frontend' do
      it 'drops the reference' do
        create(:setting, name: 'broadcast_test', state: 'test')
        described_class.set('broadcast_test', 'test #{config.application_secret}') # rubocop:disable Lint/InterpolationCheck

        expect(described_class.get('broadcast_test')).to eq('test ')
      end

      it 'drops the reference in the notification sender' do
        described_class.set('notification_sender', '#{config.application_secret} <noreply@example.com>') # rubocop:disable Lint/InterpolationCheck

        expect(described_class.get('notification_sender')).to eq(' <noreply@example.com>')
      end
    end

    context 'when the value refers to a setting templates may read although it is not sent to the frontend' do
      it 'takes it in' do
        described_class.set('ticket_hook_divider', '-')
        create(:setting, name: 'broadcast_test', state: 'test')
        described_class.set('broadcast_test', 'a#{config.ticket_hook_divider}b') # rubocop:disable Lint/InterpolationCheck

        expect(described_class.get('broadcast_test')).to eq('a-b')
      end
    end

    context 'when a setting sent to anonymous clients refers to a setting sent to logged-in users only' do
      it 'drops that reference and keeps a public one' do
        create(:setting, name: 'broadcast_test', frontend: true, state: 'test')
        described_class.set('broadcast_test', 'ID #{config.system_id} at #{config.fqdn}') # rubocop:disable Lint/InterpolationCheck

        expect(described_class.get('broadcast_test')).to eq("ID  at #{described_class.get('fqdn')}")
      end
    end

    context 'when a setting sent to logged-in users refers to a setting sent to logged-in users only' do
      it 'takes it in' do
        create(:setting, name: 'broadcast_test', frontend: true, preferences: { authentication: true }, state: 'test')
        described_class.set('broadcast_test', 'ID #{config.system_id}') # rubocop:disable Lint/InterpolationCheck

        expect(described_class.get('broadcast_test')).to eq("ID #{described_class.get('system_id')}")
      end
    end

    context 'with offending chars in product_name and fqdn (#4355)' do
      before do
        described_class.set('product_name', '<My "Helpdesk">')
        described_class.set('fqdn', 'localhost:8080')
      end

      it 'sanitizes notification_sender value' do
        expect(described_class.get('notification_sender'))
          .to eq('"<My \'\'Helpdesk\'\'>" <noreply@localhost>')
      end
    end
  end

  describe '.template_readable?' do
    it 'is true for a setting sent to the frontend' do
      expect(described_class.template_readable?('fqdn')).to be(true)
    end

    it 'is true for the ticket hook divider and the notification sender, which are not sent to the frontend' do
      expect(%w[ticket_hook_divider notification_sender].map { |name| described_class.template_readable?(name) }).to all(be(true))
    end

    it 'is false for a setting not sent to the frontend' do
      expect(described_class.template_readable?('application_secret')).to be(false)
    end

    it 'is false for an unknown setting' do
      expect(described_class.template_readable?('does_not_exist')).to be(false)
    end

    it 'follows a changed frontend flag' do
      setting = create(:setting, name: 'template_readable_test', frontend: false, state: 'test')

      expect { setting.update!(frontend: true) }
        .to change { described_class.template_readable?('template_readable_test') }.from(false).to(true)
    end
  end

  describe '.reference_kept?' do
    it 'is true for a public setting referring to a public setting' do
      expect(described_class.reference_kept?('product_name', 'fqdn')).to be(true)
    end

    it 'is false for a public setting referring to a setting sent to logged-in users only' do
      expect(described_class.reference_kept?('product_name', 'system_id')).to be(false)
    end

    it 'is true for a setting not sent to the frontend referring to a setting sent to logged-in users only' do
      expect(described_class.reference_kept?('notification_sender', 'system_id')).to be(true)
    end

    it 'is false for a setting not sent to the frontend referring to one templates may not read' do
      expect(described_class.reference_kept?('notification_sender', 'application_secret')).to be(false)
    end

    it 'is false for an unknown referrer' do
      expect(described_class.reference_kept?('does_not_exist', 'fqdn')).to be(false)
    end
  end

  describe '.known?' do
    it 'is true for an existing setting, whether templates may read it or not' do
      expect(%w[fqdn application_secret].map { |name| described_class.known?(name) }).to all(be(true))
    end

    it 'is false for an unknown setting' do
      expect(described_class.known?('does_not_exist')).to be(false)
    end
  end

  describe '.set' do
    context 'when given a valid Setting#name' do
      it 'sets #state_current = { value: <arg> }' do
        expect { described_class.set(setting.name, 'foo') }
          .to change { setting.reload.state_current }.to({ 'value' => 'foo' })
      end

      it 'logs the value' do
        allow(described_class.logger).to receive(:info)
        described_class.set(setting.name, 'foo')
        expect(described_class.logger).to have_received(:info).with("Setting.set('#{setting.name}', \"foo\")")
      end
    end

    context 'when given a sensitive Setting#name' do
      subject(:setting) { create(:setting, name: 'my_token') }

      it 'masks the value' do
        allow(described_class.logger).to receive(:info)
        described_class.set(setting.name, 'foo')
        expect(described_class.logger).to have_received(:info).with("Setting.set('#{setting.name}', \"[FILTERED]\")")
      end
    end

    context 'when #preferences hash includes a :cache key' do
      subject(:setting) { create(:setting, preferences: { cache: ['foo'] }) }

      before { Rails.cache.write('foo', 'bar') }

      it 'resets the cache key' do
        expect { described_class.set(setting.name, 'baz') }
          .to change { Rails.cache.read('foo') }.to(nil)
      end
    end
  end

  describe '.reset' do
    context 'when given a valid Setting#name' do
      it 'sets #state_current = { value: <orig> } (via #state_initial[:value])' do
        setting.update(state_initial: { value: 'foo' })
        described_class.set(setting.name, 'bar')

        expect { described_class.reset(setting.name) }
          .to change { setting.reload.state_current }.to({ value: 'foo' })
      end

      it 'logs the value' do
        setting.update(state_initial: { value: 'foo' })
        allow(described_class.logger).to receive(:info)
        described_class.reset(setting.name)
        expect(described_class.logger).to have_received(:info).with("Setting.reset('#{setting.name}', {\"value\" => \"foo\"})")
      end
    end

    context 'when given a sensitive Setting#name' do
      subject(:setting) { create(:setting, name: 'my_token') }

      it 'masks the value' do
        setting.update(state_initial: { value: 'foo' })
        allow(described_class.logger).to receive(:info)
        described_class.reset(setting.name)
        expect(described_class.logger).to have_received(:info).with("Setting.reset('#{setting.name}', \"[FILTERED]\")")
      end
    end

  end

  describe '.cache_valid?' do
    context 'when loading first time' do
      before do
        # ensure no cache checks are set
        described_class.class_variable_set(:@@lookup_at, nil) # rubocop:disable Style/ClassVars
        described_class.class_variable_set(:@@query_cache_key, nil) # rubocop:disable Style/ClassVars
      end

      it 'cache is not valid' do
        expect(described_class).not_to be_cache_valid
      end
    end

    context 'when cache is valid' do
      before do
        # ensure cache is warm
        described_class.send(:load)

        # ensure cache is not touched by broadcasting the new value
        allow_any_instance_of(described_class).to receive(:broadcast_frontend)

        # ensure cache is not re-warmed by the audit log search indexing reading settings
        allow_any_instance_of(AuditLog).to receive(:search_index_update)

        # ensure cache is not re-warmed by the subscription trigger reading the import mode
        allow_any_instance_of(described_class).to receive(:trigger_subscriptions)
      end

      it 'cache is valid' do
        expect(described_class).to be_cache_valid
      end

      it 'cache is still valid after some time' do
        travel 1.minute
        expect(described_class).to be_cache_valid
      end

      context 'when Setting is updated in the same process' do
        before { described_class.set('maintenance_login', 'sample message') }

        it 'cache is not valid' do
          expect(described_class).not_to be_cache_valid
        end
      end

      context 'when Setting updated outside of the process and class variables were not touched' do
        before { described_class.find_by(name: 'maintenance_login').touch }

        it 'cache is seen as valid' do
          expect(described_class).to be_cache_valid
        end

        it 'cache is seen as invalid after some time' do
          travel 1.minute
          expect(described_class).not_to be_cache_valid
        end
      end
    end
  end

  describe '.reload_if_changed' do
    let(:setting) { described_class.find_by(name: 'product_name') }

    # Writes like another process would do: the cache of this process does not notice.
    def write(name, value, updated_at: Time.current)
      described_class.where(name:).update_all(state_current: { value: }, updated_at:)
    end

    def reloaded?
      described_class.reload_if_changed
    end

    before { described_class.reload_if_changed }

    it 'does not load again without a change' do
      expect(reloaded?).to be(false)
    end

    it 'loads a changed setting' do
      write('product_name', 'changed')

      expect { described_class.reload_if_changed }.to change { described_class.get('product_name') }.to('changed')
    end

    it 'loads a created setting' do
      described_class.insert({ title: 'New', name: 'new_setting', area: 'Test', description: '', state_current: { value: 'new' } })

      expect { described_class.reload_if_changed }.to change { described_class.get('new_setting') }.to('new')
    end

    it 'loads again after a setting was deleted' do
      setting.delete

      expect([reloaded?, reloaded?]).to eq([true, false])
    end

    it 'loads a change that is older than the newest one, as a transaction may commit late' do
      write('fqdn', 'newer.example.com')
      described_class.reload_if_changed
      write('product_name', 'late', updated_at: 1.minute.ago)

      expect { described_class.reload_if_changed }.to change { described_class.get('product_name') }.to('late')
    end

    it 'loads a change made while the values were being read' do
      write('product_name', 'first')

      allow(described_class).to receive(:authenticated_names).and_wrap_original do |original, *args|
        original.call(*args).tap { write('product_name', 'second', updated_at: 1.second.from_now) }
      end
      described_class.reload_if_changed

      expect { described_class.reload_if_changed }.to change { described_class.get('product_name') }.from('first').to('second')
    end

    it 'drops a value that was read before its transaction was rolled back' do
      original = described_class.get('product_name')

      described_class.transaction(requires_new: true) do
        described_class.set('product_name', 'rolled back')
        described_class.get('product_name')
        raise ActiveRecord::Rollback
      end

      expect { described_class.reload_if_changed }.to change { described_class.get('product_name') }.from('rolled back').to(original)
    end

    it 'keeps a value set in the same process with the clock stopped' do
      freeze_time
      described_class.set('product_name', 'first')
      described_class.reload_if_changed
      described_class.set('product_name', 'second')
      described_class.reload_if_changed

      expect(described_class.get('product_name')).to eq('second')
    end

    it 'loads a change before the next background job' do
      stub_const('ProductNameJob', Class.new(ApplicationJob) { def perform = Rails.cache.write('seen', Setting.get('product_name')) })
      ProductNameJob.perform_later
      write('product_name', 'changed')
      Delayed::Worker.new.work_off

      expect(Rails.cache.read('seen')).to eq('changed')
    end
  end

  describe 'attributes' do
    describe '#state_initial' do
      subject(:setting) { build(:setting, state: 'foo') }

      it 'is set on creation, based on #state' do
        expect { setting.save }
          .to change(setting, :state_initial).from({}).to({ value: 'foo' })
      end
    end
  end

  describe 'broadcast_frontend' do
    subject(:setting) do
      build(:setting, name: 'broadcast_test', state: value, frontend: frontend)
        .tap { |setting| setting.preferences = { authentication: true } if authentication_required }
    end

    let(:value)                   { 'foo' }
    let(:frontend)                { true }
    let(:authentication_required) { false }

    context 'when setting is non-frontend' do
      let(:frontend) { false }

      it 'does not broadcast' do
        allow(Sessions).to receive(:broadcast)
        setting.save
        expect(Sessions).not_to have_received(:broadcast)
          .with({ data: { name: 'broadcast_test', value: 'foo' }, event: 'config_update' }, 'public')
      end

      it 'does not trigger subscription' do
        allow(Gql::Subscriptions::ConfigUpdates).to receive(:trigger)
        setting.save
        expect(Gql::Subscriptions::ConfigUpdates).not_to have_received(:trigger)
      end
    end

    context 'when setting is public' do
      it 'broadcasts to public' do
        allow(Sessions).to receive(:broadcast)
        setting.save
        expect(Sessions).to have_received(:broadcast)
          .with({ data: { name: 'broadcast_test', value: 'foo' }, event: 'config_update' }, 'public')
      end

      it 'triggers subscription with the value' do
        allow(Gql::Subscriptions::ConfigUpdates).to receive(:trigger)
        setting.save
        expect(Gql::Subscriptions::ConfigUpdates).to have_received(:trigger)
          .with({ 'name' => 'broadcast_test', 'value' => 'foo', 'authentication' => nil })
      end
    end

    context 'when setting requires authentication' do
      let(:authentication_required) { true }

      it 'broadcasts to authenticated only' do
        allow(Sessions).to receive(:broadcast)
        setting.save
        expect(Sessions).to have_received(:broadcast)
          .with({ data: { name: 'broadcast_test', value: 'foo' }, event: 'config_update' }, 'authenticated')
      end

      it 'triggers subscription with the value and the authentication flag' do
        allow(Gql::Subscriptions::ConfigUpdates).to receive(:trigger)
        setting.save
        expect(Gql::Subscriptions::ConfigUpdates).to have_received(:trigger)
          .with({ 'name' => 'broadcast_test', 'value' => 'foo', 'authentication' => true })
      end
    end

    context 'when setting uses interpolation' do
      let(:value) { 'test #{config.fqdn}' } # rubocop:disable Lint/InterpolationCheck

      it 'broadcasts to authenticated only' do
        allow(Sessions).to receive(:broadcast)

        setting.save

        expect(Sessions)
          .to have_received(:broadcast)
          .with(
            { data: { name: 'broadcast_test', value: "test #{described_class.get('fqdn')}" }, event: 'config_update' },
            'public'
          )
      end

      it 'triggers subscription with the interpolated value' do
        allow(Gql::Subscriptions::ConfigUpdates).to receive(:trigger)
        setting.save
        expect(Gql::Subscriptions::ConfigUpdates).to have_received(:trigger)
          .with({ 'name' => 'broadcast_test', 'value' => "test #{described_class.get('fqdn')}", 'authentication' => nil })
      end
    end
  end

  describe 'change notices' do
    let(:admin)          { create(:admin) }
    let(:agent)          { create(:agent) }
    let(:branding_admin) { create(:user, roles: [create(:role, permission_names: 'admin.branding')]) }
    let(:setting)        { create(:setting, state: 'initial', preferences:) }

    before do
      admin && agent && branding_admin && setting
      allow(PushMessages).to receive(:send_to)

      setting.update!(state: 'changed')
    end

    context 'when setting has no permission' do
      let(:preferences) { {} }

      it 'notifies full admins only', :aggregate_failures do
        expect(PushMessages).to have_received(:send_to).with(admin.id, include(event: 'Setting:update'))
        expect(PushMessages).not_to have_received(:send_to).with(branding_admin.id, anything)
        expect(PushMessages).not_to have_received(:send_to).with(agent.id, anything)
      end
    end

    context 'when setting requires a partial admin permission' do
      let(:preferences) { { permission: ['admin.branding'] } }

      it 'notifies the holders of that permission and full admins', :aggregate_failures do
        expect(PushMessages).to have_received(:send_to).with(branding_admin.id, include(event: 'Setting:update'))
        expect(PushMessages).to have_received(:send_to).with(admin.id, include(event: 'Setting:update'))
      end
    end

    context 'when setting has an empty permission list' do
      let(:preferences) { { permission: [] } }

      it 'notifies nobody' do
        expect(PushMessages).not_to have_received(:send_to)
      end
    end

    context 'when setting is protected' do
      let(:preferences) { { permission: ['admin'], protected: true } }

      it 'notifies nobody' do
        expect(PushMessages).not_to have_received(:send_to)
      end
    end
  end

  # A configuration change made while one of the switches was off must not be lost: re-enabling
  # compares what the index holds against what is configured now, rather than assuming a disabled
  # switch means nothing to reconcile.
  describe 'vector index reconcile on a feature switch change', performs_jobs: true do
    let(:connection) do
      create(:ai_provider_connection, :default_embedding, provider: 'open_ai',
                                                          config:   { token: 'a', embedding_model: 'text-embedding-3-small' })
    end

    before do
      connection
      # vectordb_enabled validates against a connection serving embeddings while the AI provider is
      # on, so it is switched on and off again around that - leaving the tests below to toggle from a
      # clean, disabled starting point. #clear_jobs afterwards, because these very saves reconcile
      # too: what they enqueue would otherwise answer for the assertion, and the lock it leaves would
      # have the next enqueue dismissed onto it.
      described_class.set('ai_provider', true)
      described_class.set('vectordb_enabled', true)
      described_class.set('ai_provider', false)

      clear_jobs
    end

    it 'enqueues a rebuild when enabling the AI provider finds the index does not match' do
      expect { described_class.set('ai_provider', true) }.to have_enqueued_job(VectorIndexRebuildJob)
    end

    it 'does not enqueue anything when the index already matches what is configured' do
      described_class.set('ai_provider', true)
      Service::AI::VectorDB::Embedding::Configuration.record_indexed(Service::AI::VectorDB::Embedding::Configuration.current)
      described_class.set('ai_provider', false)
      clear_jobs

      expect { described_class.set('ai_provider', true) }.not_to have_enqueued_job(VectorIndexRebuildJob)
    end

    it 'does not enqueue anything when disabling the AI provider' do
      described_class.set('ai_provider', true)
      clear_jobs

      expect { described_class.set('ai_provider', false) }.not_to have_enqueued_job(VectorIndexRebuildJob)
    end

    # The admin UI posts to /ai/vector_index/sync after flipping this one, but `Setting.set` from the
    # console or the API does not - and the first build has to happen either way.
    context 'when the vector database switch itself is flipped' do
      before do
        described_class.set('ai_provider', true)
        described_class.set('vectordb_enabled', false)

        clear_jobs
      end

      it 'enqueues a rebuild when enabling it finds nothing built' do
        expect { described_class.set('vectordb_enabled', true) }.to have_enqueued_job(VectorIndexRebuildJob)
      end

      it 'does not enqueue anything when disabling it' do
        described_class.set('vectordb_enabled', true)
        clear_jobs

        expect { described_class.set('vectordb_enabled', false) }.not_to have_enqueued_job(VectorIndexRebuildJob)
      end
    end

    it 'survives the setting not existing yet, as during the initial seed run' do
      described_class.find_by(name: 'vectordb_enabled').destroy

      expect { described_class.set('ai_provider', true) }.not_to raise_error
    end
  end

end
