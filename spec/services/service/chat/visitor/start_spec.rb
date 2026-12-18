# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The legacy counterpart is lib/sessions/event/chat_session_init.rb.
RSpec.describe Service::Chat::Visitor::Start do
  subject(:service) { described_class.execute(topic_id:, url:, remote_ip:, origin:) }

  let(:topic)       { create(:chat) }
  let(:other_topic) { create(:chat) }
  let(:topic_id)    { topic.id }
  let(:url)         { 'https://website.example.com/pricing?plan=1' }
  let(:remote_ip)   { '203.0.113.5' }
  let(:origin)      { 'https://website.example.com' }

  before do
    Setting.set('chat', true)

    agent = create(:agent)
    create(:'chat/agent', updated_by: agent, created_by: agent)

    allow(Service::GeoIp).to receive(:location)
    allow(Chat).to receive(:broadcast_agent_state_update)
  end

  it 'creates a waiting session of the topic, as the old widget does', :aggregate_failures do
    session = service[:session]

    expect(session).to be_persisted.and have_attributes(chat_id: topic.id, state: 'waiting', name: '', user_id: nil)
    expect(session.preferences).to eq(
      'url'          => 'https://website.example.com/pricing?plan=1',
      'participants' => [],
      'remote_ip'    => '203.0.113.5',
      'geo_ip'       => nil,
      'dns_name'     => nil,
    )
  end

  # The widget can run in a browser that is logged in to Zammad as well.
  context 'with a user logged in' do
    subject(:service) { UserInfo.with_user_id(create(:agent).id) { described_class.execute(topic_id:, url:, remote_ip:, origin:) } }

    it 'creates the session without an author all the same' do
      expect(service[:session]).to have_attributes(created_by_id: nil, updated_by_id: nil)
    end
  end

  it 'counts the visitor as present from the start' do
    expect(service[:session].reload.visitor_heartbeat_at).to be_within(1.minute).of(Time.current)
  end

  it 'gives the session a token' do
    expect(service[:session].session_id).to match(Chat::Session::TOKEN)
  end

  it 'tells the agents of the topic' do
    service

    expect(Chat).to have_received(:broadcast_agent_state_update).with([topic.id])
  end

  # A slow lookup would outlast the time the widget waits for the answer.
  it 'has the location and the host name of the visitor looked up afterwards', :aggregate_failures, performs_jobs: true do
    session = service[:session]

    expect(ChatSessionVisitorLookupJob).to have_been_enqueued.with(session.id)
    expect(Service::GeoIp).not_to have_received(:location)
  end

  it 'returns the first position in an empty waiting list' do
    expect(service[:position]).to eq(1)
  end

  context 'with visitors waiting already' do
    before do
      create(:'chat/session', chat: topic, state: 'waiting')
      create(:'chat/session', chat: topic, state: 'running')
      create(:'chat/session', chat: other_topic, state: 'waiting')
    end

    it 'returns the position behind those of the topic' do
      expect(service[:position]).to eq(2)
    end
  end

  context 'without an IP address' do
    let(:remote_ip) { nil }

    it 'looks nothing up', :aggregate_failures, performs_jobs: true do
      expect { service }.not_to have_enqueued_job(ChatSessionVisitorLookupJob)

      expect(Service::GeoIp).not_to have_received(:location)
      expect(Chat::Session.last.preferences).to include('remote_ip' => nil, 'geo_ip' => nil)
    end
  end

  describe 'address of the page' do
    ['javascript:alert(1)', 'data:text/html,<b>x</b>', '/pricing', 'https://website.example.com/a b', "https://website.example.com/#{'a' * 2048}", nil].each do |address|
      context "with #{address.to_s.truncate(40).inspect}" do
        let(:url) { address }

        it 'is not kept' do
          expect(service[:session].preferences['url']).to be_nil
        end
      end
    end

    context 'with an address in capital letters and surrounding spaces' do
      let(:url) { ' HTTP://WEBSITE.EXAMPLE.COM/ ' }

      it 'is kept without the spaces' do
        expect(service[:session].preferences['url']).to eq('HTTP://WEBSITE.EXAMPLE.COM/')
      end
    end
  end

  # Unlike in the legacy event: whether the topic is offered to the visitor is the answer of
  #   Service::Chat::VisitorState, which is covered there.
  describe 'a topic that is not offered to the visitor' do
    shared_examples 'refusing the start' do
      it 'is forbidden and creates no session', :aggregate_failures do
        expect { service }.to raise_error(Exceptions::Forbidden, 'A chat cannot be started in this chat topic.')

        expect(Chat::Session.where(chat: topic)).to be_empty
        expect(Chat).not_to have_received(:broadcast_agent_state_update)
      end
    end

    context 'with the IP address of the visitor blocked' do
      let(:topic) { create(:chat, block_ip: remote_ip) }

      include_examples 'refusing the start'
    end

    context 'with another website than the allowed ones' do
      let(:topic) { create(:chat, allowed_websites: 'zammad.com') }

      include_examples 'refusing the start'
    end

    context 'without an agent available' do
      before { Chat::Agent.destroy_all }

      include_examples 'refusing the start'
    end

    context 'with a full waiting list' do
      let(:topic) { create(:chat, max_queue: 1) }

      before { create(:'chat/session', chat: topic, state: 'waiting') }

      it 'is forbidden and creates no further session', :aggregate_failures do
        expect { service }.to raise_error(Exceptions::Forbidden)

        expect(Chat::Session.where(chat: topic).count).to eq(1)
      end
    end
  end

  # Each visitor on a connection of their own, the first one not committed yet. A request has
  #   the query cache on, which remembers the waiting list from before the wait.
  context 'with another visitor who takes the last place of the waiting list at the same moment', :ensure_threads_exited do
    self.use_transactional_tests = false

    let!(:topic)    { create(:chat, max_queue: 1) }
    let(:remote_ip) { nil }

    after do
      users = Chat::Agent.pluck(:updated_by_id)
      Chat::Session.where(chat: topic).destroy_all
      topic.destroy!
      Chat::Agent.delete_all
      User.where(id: users).destroy_all
      Setting.set('chat', false)
    end

    it 'waits for the other start and is forbidden then', :aggregate_failures do
      with_uncommitted_concurrent_write(-> { described_class.execute(topic_id:, url:, remote_ip:, origin:) }) do
        expect { ActiveRecord::Base.cache { service } }.to raise_error(Exceptions::Forbidden)
      end

      expect(Chat::Session.where(chat: topic).count).to eq(1)
    end
  end

  shared_examples 'starting nothing' do
    it 'finds no topic and creates no session', :aggregate_failures do
      expect { service }.to raise_error(ActiveRecord::RecordNotFound, 'Could not find the chat topic.')

      expect(Chat::Session.count).to eq(0)
      expect(Chat).not_to have_received(:broadcast_agent_state_update)
    end
  end

  context 'with a topic that does not exist' do
    let(:topic_id) { 0 }

    include_examples 'starting nothing'
  end

  context 'with a topic that is switched off' do
    let(:topic) { create(:chat, active: false) }

    include_examples 'starting nothing'
  end
end
