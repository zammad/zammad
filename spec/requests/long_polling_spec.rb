# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'LongPolling', type: :request do

  let(:agent) do
    create(:agent)
  end

  before do
    Sessions.sessions.each do |client_id|
      Sessions.destroy(client_id)
    end
  end

  describe 'request handling' do

    it 'receive without client_id - no user login' do
      post '/api/v1/message_receive', params: { data: {} }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to be_a(Hash)
      expect(json_response['error']).to eq('Invalid client_id received!')
    end

    it 'send without client_id - no user login' do
      post '/api/v1/message_send', params: { data: {} }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json_response).to be_a(Hash)
      expect(json_response['client_id']).to be_a_uuid

      client_id = json_response['client_id']
      post '/api/v1/message_send', params: { client_id: client_id, data: { event: 'anything' } }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json_response).to be_a(Hash)
      expect(json_response['client_id']).to be_a_uuid

      post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to be_a(Hash)
      expect(json_response['error']).to eq('Invalid client_id received!')
    end

    it 'receive without client_id' do
      authenticated_as(agent, via: :browser)
      post '/api/v1/message_receive', params: { data: {} }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to be_a(Hash)
      expect(json_response['error']).to eq('Invalid client_id received!')
    end

    it 'receive without wrong client_id' do
      authenticated_as(agent, via: :browser)
      post '/api/v1/message_receive', params: { client_id: 'not existing', data: {} }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to be_a(Hash)
      expect(json_response['error']).to eq('Invalid client_id received!')
    end

    it 'send without client_id' do
      authenticated_as(agent, via: :browser)
      post '/api/v1/message_send', params: { data: {} }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json_response).to be_a(Hash)
      expect(json_response['client_id']).to be_a_uuid
    end

    it 'send with client_id' do
      Sessions.create('123456', {}, { type: 'ajax' })
      authenticated_as(agent, via: :browser)
      post '/api/v1/message_send', params: { client_id: '123456', data: {} }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json_response).to be_a(Hash)
      expect(json_response).to eq({})
    end
  end

  describe 'session ownership' do
    let(:client_id) { SecureRandom.uuid }
    let(:message)   { { 'event' => 'example', 'data' => { 'key' => 'value' } } }

    context 'when the session belongs to a websocket connection' do
      before do
        Sessions.create(client_id, {}, { type: 'websocket' })
        Sessions.send(client_id, message)
      end

      it 'rejects receiving and keeps the queue', :aggregate_failures do
        post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response['error']).to eq('Invalid client_id received!')
        expect(Sessions.queue(client_id)).to eq([message])
      end

      it 'does not use the session for sending', :aggregate_failures do
        post '/api/v1/message_send', params: { client_id: client_id, data: { event: 'login' } }, as: :json

        expect(response).to have_http_status(:ok)
        expect(json_response['client_id']).to be_a_uuid
        expect(json_response['client_id']).not_to eq(client_id)
        expect(Sessions.get(client_id)).to include(meta: include(type: 'websocket'))
      end
    end

    context 'when the session gets bound to a user while a request is waiting' do
      before do
        Sessions.create(client_id, {}, { type: 'ajax' })

        allow(Sessions).to receive(:touch).and_wrap_original do |original, *args|
          original.call(*args).tap do
            Sessions.create(client_id, { 'id' => agent.id }, { type: 'ajax' })
            Sessions.send(client_id, message)
          end
        end
      end

      it 'ends the request and keeps the queue', :aggregate_failures do
        post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response['error']).to eq('Invalid client_id in receive loop!')
        expect(Sessions.queue(client_id)).to include(message)
      end
    end

    context 'when the session gets bound to a user right before the queue is read' do
      before do
        Sessions.create(client_id, {}, { type: 'ajax' })

        allow(Sessions).to receive(:queue).and_wrap_original do |original, *args|
          Sessions.create(client_id, { 'id' => agent.id }, { type: 'ajax' })
          Sessions.send(client_id, message)
          original.call(*args).tap { |queue| read_messages.concat(queue) }
        end
      end

      let(:read_messages) { [] }

      it 'does not return the queue', :aggregate_failures do
        post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response['error']).to eq('Invalid client_id in receive loop!')
        expect(read_messages).to include(message)
        expect(Sessions.get(client_id)).to include(user: { 'id' => agent.id })
      end
    end

    context 'when the session gets removed after the last queue read' do
      let(:queue_reads) { [] }

      before do
        Sessions.create(client_id, {}, { type: 'ajax' })

        allow(Sessions).to receive(:queue).and_wrap_original do |original, *args|
          original.call(*args).tap { queue_reads.push(true) }
        end

        allow_any_instance_of(LongPollingController).to receive(:sleep) do
          Sessions.destroy(client_id) if queue_reads.size == 3
        end
      end

      it 'ends the request', :aggregate_failures do
        post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response['error']).to eq('Invalid client_id in receive loop!')
      end
    end

    context 'when the session gets removed while a request is waiting' do
      before do
        Sessions.create(client_id, {}, { type: 'ajax' })

        allow(Sessions).to receive(:touch).and_wrap_original do |original, *args|
          original.call(*args).tap { Sessions.destroy(client_id) }
        end
      end

      it 'ends the request', :aggregate_failures do
        post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response['error']).to eq('Invalid client_id in receive loop!')
      end
    end

    context 'when the session belongs to another user' do
      let(:other_agent) { create(:agent) }

      before do
        Sessions.create(client_id, { 'id' => agent.id }, { type: 'ajax' })
        Sessions.send(client_id, message)
      end

      it 'rejects receiving for another user and keeps the queue', :aggregate_failures do
        authenticated_as(other_agent, via: :browser)
        post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(Sessions.queue(client_id)).to include(message)
      end

      it 'rejects receiving without a user and keeps the queue', :aggregate_failures do
        post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(Sessions.queue(client_id)).to include(message)
      end

      it 'does not use the session for sending', :aggregate_failures do
        authenticated_as(other_agent, via: :browser)
        post '/api/v1/message_send', params: { client_id: client_id, data: { event: 'login' } }, as: :json

        expect(response).to have_http_status(:ok)
        expect(json_response['client_id']).to be_a_uuid
        expect(json_response['client_id']).not_to eq(client_id)
        expect(Sessions.get(json_response['client_id'])).to include(user: include('id' => other_agent.id))
        expect(Sessions.get(client_id)).to include(user: { 'id' => agent.id })
      end
    end

    context 'with a client of the browser session' do
      let(:client_id) do
        authenticated_as(agent, via: :browser)
        post '/api/v1/message_send', params: { data: { event: 'login' } }, as: :json

        json_response['client_id']
      end

      before do
        Sessions.send(client_id, message)

        allow_any_instance_of(LongPollingController).to receive(:sleep)
      end

      def poll_messages
        post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json
      end

      it 'returns the queue', :aggregate_failures do
        poll_messages

        expect(response).to have_http_status(:ok)
        expect(json_response).to include(message)
      end

      context 'when the browser session ends while a request is waiting' do
        before do
          # "Sign out everywhere else" in another browser ends this one's session.
          allow(Sessions).to receive(:touch).and_wrap_original do |original, *args|
            original.call(*args).tap { agent.terminate_other_sessions('another-session-id') }
          end
        end

        it 'discards the queued updates', :aggregate_failures do
          poll_messages

          expect(response).to have_http_status(:unprocessable_content)
          expect(Sessions.get(client_id)).to include(user: {})
          expect(Sessions.queue(client_id)).to eq([])
        end
      end

      context 'when the browser session ends after the request read the queue' do
        before do
          allow(Sessions).to receive(:queue).and_wrap_original do |original, *args|
            original.call(*args).tap { agent.terminate_other_sessions('another-session-id') }
          end
        end

        it 'does not return the queue', :aggregate_failures do
          poll_messages

          expect(response).to have_http_status(:unprocessable_content)
          expect(json_response['error']).to eq('Invalid client_id in receive loop!')
        end
      end

      context 'when the stored session is gone before the client is logged out' do
        before do
          allow(Sessions).to receive(:queue).and_wrap_original do |original, *args|
            original.call(*args).tap do
              Session.find_by(session_id: Sessions.get(client_id).dig(:user, 'session_id')).destroy
            end
          end
        end

        it 'does not return the queue', :aggregate_failures do
          poll_messages

          expect(response).to have_http_status(:unprocessable_content)
          expect(json_response['error']).to eq('Invalid client_id in receive loop!')
        end
      end
    end

    context 'when the session belongs to the current user, registered before the session was carried along' do
      before do
        Sessions.create(client_id, { 'id' => agent.id }, { type: 'ajax' })
        Sessions.send(client_id, message)
      end

      it 'asks the client to register again and keeps the queue', :aggregate_failures do
        authenticated_as(agent, via: :browser)
        post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response['error']).to eq('Invalid client_id received!')
        expect(Sessions.queue(client_id)).to include(message)
      end
    end
  end

  describe 'authentication types' do
    let(:token) { create(:token, user: agent, permissions: %w[user_preferences.calendar]) }

    it 'creates a session for a browser session' do
      authenticated_as(agent, via: :browser)
      post '/api/v1/message_send', params: { data: { event: 'login' } }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json_response['client_id']).to be_a_uuid
      expect(Sessions.get(json_response['client_id'])).to include(user: include('id' => agent.id))
    end

    it 'binds the session to the stored browser session' do
      authenticated_as(agent, via: :browser)
      post '/api/v1/message_send', params: { data: { event: 'login' } }, as: :json

      stored_session_id = Sessions.get(json_response['client_id']).dig(:user, 'session_id')

      expect(Session.find_by(session_id: stored_session_id).data['user_id']).to eq(agent.id)
    end

    it 'rejects sending via API token' do
      authenticated_as(agent, token: token)
      post '/api/v1/message_send', params: { data: { event: 'login' } }, as: :json
      expect(response).to have_http_status(:forbidden)
      expect(json_response['error']).to eq('Only session based authentication is supported!')
      expect(Sessions.sessions).to be_empty
    end

    it 'rejects receiving via API token' do
      client_id = SecureRandom.uuid
      Sessions.create(client_id, { 'id' => agent.id }, { type: 'ajax' })

      authenticated_as(agent, token: token)
      post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json
      expect(response).to have_http_status(:forbidden)
      expect(json_response['error']).to eq('Only session based authentication is supported!')
    end

    it 'rejects sending via HTTP basic auth' do
      authenticated_as(agent)
      post '/api/v1/message_send', params: { data: { event: 'login' } }, as: :json
      expect(response).to have_http_status(:forbidden)
      expect(json_response['error']).to eq('Only session based authentication is supported!')
      expect(Sessions.sessions).to be_empty
    end

    it 'rejects receiving via HTTP basic auth' do
      client_id = SecureRandom.uuid
      Sessions.create(client_id, { 'id' => agent.id }, { type: 'ajax' })

      authenticated_as(agent)
      post '/api/v1/message_receive', params: { client_id: client_id, data: {} }, as: :json
      expect(response).to have_http_status(:forbidden)
      expect(json_response['error']).to eq('Only session based authentication is supported!')
    end
  end

  describe 'path traversal protection' do
    it 'rejects client_id containing directory traversal on message_receive' do
      target = Rails.root.join('tmp/poc_path_traversal_test.txt')
      File.write(target, 'still here')

      authenticated_as(agent, via: :browser)
      post '/api/v1/message_receive', params: { client_id: '../poc_path_traversal_test.txt', data: {} }, as: :json

      expect(File.exist?(target)).to be(true)
      expect(response).to have_http_status(:unprocessable_content)
    ensure
      FileUtils.rm_f(target)
    end

    it 'rejects client_id containing directory traversal on message_send' do
      target = Rails.root.join('tmp/poc_path_traversal_send.txt')
      File.write(target, 'still here')

      authenticated_as(agent, via: :browser)
      post '/api/v1/message_send', params: { client_id: '../poc_path_traversal_send.txt', data: { event: 'login' } }, as: :json

      expect(File.exist?(target)).to be(true)
      expect(response).to have_http_status(:ok)
      expect(json_response['client_id']).to be_a_uuid
    ensure
      FileUtils.rm_f(target)
    end

    it 'rejects client_id with null bytes' do
      authenticated_as(agent, via: :browser)
      post '/api/v1/message_receive', params: { client_id: "valid-id\x00/../etc/passwd", data: {} }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'accepts valid UUID client_id' do
      client_id = SecureRandom.uuid
      Sessions.create(client_id, { 'id' => agent.id }, { type: 'ajax' })

      authenticated_as(agent, via: :browser)
      post '/api/v1/message_send', params: { client_id: client_id, data: {} }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json_response).to eq({})
    end
  end

  describe 'cross-site request handling', allow_forgery_protection: true do
    let(:admin)        { create(:admin) }
    let(:csrf_token)   { response.headers['CSRF-TOKEN'] }
    let(:event_params) { { data: { event: 'maintenance', data: { type: 'message', head: 'head', message: 'message' } } } }

    before do
      allow(Sessions::Event).to receive(:run)

      post '/api/v1/signshow', params: {}, as: :json
      post '/api/v1/signin', params: { username: admin.login, password: admin.password, fingerprint: '123456789' }, headers: { 'X-CSRF-Token' => csrf_token }
    end

    it 'rejects GET requests on message_send', :aggregate_failures do
      get '/api/v1/message_send', params: event_params

      expect(response).to have_http_status(:not_found)
      expect(Sessions::Event).not_to have_received(:run)
    end

    it 'rejects GET requests on message_receive' do
      get '/api/v1/message_receive', params: { client_id: '123456', data: {} }

      expect(response).to have_http_status(:not_found)
    end

    it 'rejects POST requests on message_send without CSRF token', :aggregate_failures do
      post '/api/v1/message_send', params: event_params, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(json_response['invalid_csrf_token']).to be(true)
      expect(Sessions::Event).not_to have_received(:run)
    end

    it 'accepts POST requests on message_send with CSRF token', :aggregate_failures do
      post '/api/v1/message_send', params: event_params, headers: { 'X-CSRF-Token' => csrf_token }, as: :json

      expect(response).to have_http_status(:ok)
      expect(Sessions::Event).to have_received(:run).with(hash_including(event: 'maintenance'))
    end
  end
end
