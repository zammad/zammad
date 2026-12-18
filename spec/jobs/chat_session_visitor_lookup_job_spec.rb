# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# Enqueuing it is covered by spec/services/service/chat/visitor/start_spec.rb.
RSpec.describe ChatSessionVisitorLookupJob, type: :job do
  subject(:perform) { described_class.perform_now(session.id) }

  let(:topic)     { create(:chat) }
  let(:remote_ip) { '203.0.113.5' }
  let(:session)   { create(:'chat/session', chat: topic, state: 'waiting', preferences: { url: 'https://website.example.com/', participants: [], remote_ip:, geo_ip: nil, dns_name: nil }) }
  let(:location)  { { 'country_code' => 'DE', 'country_name' => 'Germany', 'city_name' => 'Berlin' } }
  # A real one, so the type of what the job sets on it is checked by the resolver itself.
  let(:resolver)  { Resolv::DNS.new }

  before do
    allow(Resolv::DNS).to receive(:open).and_yield(resolver)
    allow(resolver).to receive(:getname).with(remote_ip).and_return(Resolv::DNS::Name.create('host.example.com.'))
    allow(Service::GeoIp).to receive(:location).with(remote_ip).and_return(location)
    allow(Chat).to receive(:broadcast_agent_state_update)
  end

  it 'stores the location and the host name with the session and keeps the rest' do
    perform

    expect(session.reload.preferences).to include('geo_ip' => location, 'dns_name' => 'host.example.com', 'remote_ip' => remote_ip, 'url' => 'https://website.example.com/', 'participants' => [])
  end

  context 'when the location is not found' do
    before { allow(Service::GeoIp).to receive(:location).and_return({}) }

    it 'stores the host name alone' do
      perform

      expect(session.reload.preferences).to include('geo_ip' => nil, 'dns_name' => 'host.example.com')
    end
  end

  context 'when the address has no host name' do
    before { allow(resolver).to receive(:getname).and_raise(Resolv::ResolvError) }

    it 'stores the location alone' do
      perform

      expect(session.reload.preferences).to include('geo_ip' => location, 'dns_name' => nil)
    end
  end

  # The resolver has no reader for it.
  it 'limits the time the lookup of the host name takes' do
    allow(resolver).to receive(:timeouts=).and_call_original

    perform

    expect(resolver).to have_received(:timeouts=).with(described_class::DNS_TIMEOUT)
  end

  it 'tells the agents of the topic' do
    perform

    expect(Chat).to have_received(:broadcast_agent_state_update).with([topic.id], agent_ids: [])
  end

  context 'when an agent accepted the session meanwhile' do
    let(:agent) { create(:agent) }

    before do
      session
      Chat::Session.where(id: session.id).update_all(state: 'running', user_id: agent.id)
    end

    it 'keeps what the agent changed and tells them too', :aggregate_failures do
      perform

      expect(session.reload).to have_attributes(state: 'running', user_id: agent.id)
      expect(session.preferences).to include('dns_name' => 'host.example.com')
      expect(Chat).to have_received(:broadcast_agent_state_update).with([topic.id], agent_ids: [agent.id])
    end
  end

  shared_examples 'changing nothing' do
    it 'stores nothing and tells nobody', :aggregate_failures do
      expect { perform }.not_to change { session.reload.updated_at }

      expect(Chat).not_to have_received(:broadcast_agent_state_update)
    end
  end

  context 'when neither the location nor the host name is found' do
    before do
      allow(Service::GeoIp).to receive(:location).and_return(nil)
      allow(resolver).to receive(:getname).and_raise(Resolv::ResolvError)
    end

    include_examples 'changing nothing'
  end

  context 'when the session is closed meanwhile' do
    before do
      session
      Chat::Session.where(id: session.id).update_all(state: 'closed')
    end

    include_examples 'changing nothing'
  end

  it 'runs behind the other jobs' do
    expect(described_class.priority).to eq(300)
  end

  context 'without an IP address' do
    let(:remote_ip) { nil }

    include_examples 'changing nothing'
  end

  it 'does nothing for a session that is gone' do
    expect { described_class.perform_now(0) }.not_to raise_error
  end
end
