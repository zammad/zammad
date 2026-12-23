# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe GraphqlChannel, type: :channel do
  class TestQuery < Gql::Queries::BaseQuery # rubocop:disable RSpec/LeakyConstantDeclaration, Lint/ConstantDefinitionInBlock
    type Gql::Types::UserType, null: true

    def resolve
      User.find_by id: UserInfo.current_user_id
    end
  end

  class TestPublicQuery < Gql::Queries::BaseQuery # rubocop:disable RSpec/LeakyConstantDeclaration, Lint/ConstantDefinitionInBlock
    allow_public_access!

    type String, null: false

    def resolve
      'public'
    end
  end

  class TestForeignOriginQuery < Gql::Queries::BaseQuery # rubocop:disable RSpec/LeakyConstantDeclaration, Lint/ConstantDefinitionInBlock
    allow_foreign_origin_access!

    type String, null: false

    def resolve
      "#{context[:remote_ip]} #{context[:origin]}"
    end
  end

  class TestForeignOriginMutation < Gql::Mutations::BaseMutation # rubocop:disable RSpec/LeakyConstantDeclaration, Lint/ConstantDefinitionInBlock
    allow_foreign_origin_access!
    skip_csrf_verification!

    field :success, Boolean, null: false

    def resolve
      { success: true }
    end
  end

  class TestPublicMutation < Gql::Mutations::BaseMutation # rubocop:disable RSpec/LeakyConstantDeclaration, Lint/ConstantDefinitionInBlock
    allow_public_access!
    skip_csrf_verification!

    field :success, Boolean, null: false

    def resolve
      { success: true }
    end
  end

  let(:own_origin)     { { remote_ip: '127.0.0.1', origin: 'https://support.example.org', foreign_origin?: false } }
  let(:foreign_origin) { { remote_ip: '192.0.2.7', origin: 'https://website.example.com', foreign_origin?: true } }

  let(:query) do
    <<~QUERY
      query testQuery {
        testQuery {
          id
        }
      }
    QUERY
  end

  # https://github.com/zammad/zammad/issues/5401
  describe 'setting UserInfo.current_user_id thread variable' do
    context 'when connected with a session with a user' do
      let(:user) { create(:agent) }

      it 'sets UserInfo.current_user_id for the operation' do
        stub_connection sid: '123_456', current_user: user, still_authorized?: true, **own_origin

        subscribe

        perform :execute, operationName: 'testQuery', query: query

        expect(transmissions.last).to include(
          result: include(
            data: include(testQuery: include(id: user.to_global_id.to_s))
          )
        )
      end
    end

    context 'when connected with a userless session' do
      it 'sets UserInfo.current_user_id for the operation' do
        stub_connection sid: '123_456', current_user: nil, still_authorized?: true, **own_origin

        subscribe

        perform :execute, operationName: 'testQuery', query: query

        expect(transmissions.last).to include(
          result: include(
            data: include(testQuery: be_nil)
          )
        )
      end
    end
  end

  it 'omits the setting document and variables from the action log', :aggregate_failures do
    stub_connection sid: '123_456', current_user: create(:admin), still_authorized?: true, **own_origin
    subscribe
    allow(connection.logger).to receive(:debug)

    query = 'mutation Rename($title: JSON!) { settingUpdate(name: "product_name", value: $title) { setting { name } } }'
    perform :execute, operationName: 'Rename', query:, variables: { title: 'Oak Helpdesk' }

    expect(Setting.get('product_name')).to eq('Oak Helpdesk')
    expect(connection.logger).to have_received(:debug).with(%r{GraphqlChannel#execute}) do |message|
      expect(message).to include('Rename', '[FILTERED]').and not_include('Oak Helpdesk', 'product_name')
    end
  end

  describe 'originating browser tab' do
    let(:captured) { {} }

    before do
      allow(Gql::ZammadSchema).to receive(:execute).and_wrap_original do |method, **kwargs|
        captured[:origin]         = Gql::SubscriptionOrigin.current
        captured[:browser_tab_id] = kwargs[:context][:browser_tab_id]
        method.call(**kwargs)
      end

      stub_connection sid: '123_456', current_user: create(:agent), still_authorized?: true, **own_origin

      subscribe browserTabId: 'tab-a', skipSubscriptions: %w[userCurrentTaskbarItemStateUpdates]

      perform :execute, query: '{ __typename }'
    end

    it 'applies it to the execution' do
      expect(captured[:origin]).to have_attributes(
        browser_tab_id:     'tab-a',
        skip_subscriptions: %w[userCurrentTaskbarItemStateUpdates],
      )
    end

    it 'identifies the subscriber by it' do
      expect(captured[:browser_tab_id]).to eq('tab-a')
    end
  end

  # Whether the connection may still be served is the connection's decision (see
  #   ApplicationCable::Connection#still_authorized?), the channel only follows it.
  describe 'when the connection is no longer authorized' do
    let(:user) { create(:agent) }
    let(:current_user_query) do
      <<~QUERY
        query currentUser {
          currentUser {
            id
          }
        }
      QUERY
    end

    before do
      stub_connection sid: '123_456', current_user: user, still_authorized?: still_authorized, **own_origin

      subscribe

      perform :execute, operationName: 'currentUser', query: current_user_query
    end

    context 'when the connection is still authorized' do
      let(:still_authorized) { true }

      it 'serves the operation as the user' do
        expect(transmissions.last).to include(
          result: include(
            data: include(currentUser: include(id: user.to_global_id.to_s))
          )
        )
      end
    end

    context 'when the connection is no longer authorized' do
      let(:still_authorized) { false }

      it 'serves the operation as logged out' do
        expect(transmissions.last).to include(
          result: include(
            errors: include(include(message: 'Authentication required'))
          )
        )
      end
    end
  end

  # The connection's origin check covers the form updater here, which over HTTP needs the CSRF token.
  describe 'running the form updater' do
    let(:query) do
      <<~QUERY
        query formUpdater($meta: FormUpdaterMetaInput!) {
          formUpdater(formUpdaterId: FormUpdater__Updater__Ticket__Create, relationFields: [], meta: $meta, data: {}) {
            fields
          }
        }
      QUERY
    end

    before do
      # Outside of tests, a request without a controller is not let through on that ground.
      allow(Rails.env).to receive(:test?).and_return(false)

      stub_connection sid: '123_456', current_user: create(:agent), still_authorized?: true, **own_origin

      subscribe
    end

    it 'needs no CSRF token' do
      perform :execute, operationName: 'formUpdater', query:, variables: { meta: { formId: SecureRandom.uuid } }

      expect(transmissions.last).to include(result: include(data: include(formUpdater: include(fields: be_present))))
    end
  end

  describe 'serving a foreign origin' do
    let(:connection_origin) { foreign_origin }

    before do
      stub_connection sid: nil, current_user: nil, still_authorized?: true, **connection_origin

      subscribe
    end

    it 'runs an operation made for it, with the IP address and the origin in the context' do
      perform :execute, query: '{ testForeignOriginQuery }'

      expect(transmissions.last).to include(result: include(data: include(testForeignOriginQuery: '192.0.2.7 https://website.example.com')))
    end

    it 'refuses any other public operation' do
      perform :execute, query: '{ testPublicQuery }'

      expect(transmissions.last).to include(result: include(errors: include(include(message: 'Access forbidden by TestPublicQuery'))))
    end

    it 'refuses an operation which requires authentication in the same way' do
      perform :execute, query: '{ testQuery { id } }'

      expect(transmissions.last).to include(result: include(errors: include(include(message: 'Access forbidden by TestQuery'))))
    end

    it 'subscribes to what is made for it, and its updates are sent to its stream', :aggregate_failures do
      Setting.set('chat', true)
      chat_session = create(:'chat/session', chat: create(:chat), state: 'waiting', preferences: { participants: [] })

      perform :execute, query: "subscription { chatVisitorSessionUpdates(sessionToken: \"#{chat_session.session_id}\") { position } }"

      expect(subscription.instance_variable_get(:@subscription_ids)).to be_present

      # The names of the streams are logged, the token is what opens the session.
      expect(subscription.streams.join).not_to include(chat_session.session_id)

      expect { Chat.broadcast_customer_state_update(chat_session.chat_id) }
        .to have_broadcasted_to(subscription.streams.last)
    end

    it 'refuses a public subscription', :aggregate_failures do
      perform :execute, query: 'subscription { configUpdates { setting { key } } }'

      expect(transmissions.last).to include(result: include(errors: include(include(message: 'Access forbidden by Gql::Subscriptions::ConfigUpdates'))))
      expect(subscription.instance_variable_get(:@subscription_ids)).to be_empty
    end

    context 'when running a mutation' do
      # Outside of tests, a request without a controller is not let through on that ground.
      before { allow(Rails.env).to receive(:test?).and_return(false) }

      it 'needs no controller if the mutation skips the CSRF verification' do
        perform :execute, query: 'mutation { testForeignOriginMutation { success } }'

        expect(transmissions.last).to include(result: include(data: include(testForeignOriginMutation: include(success: true))))
      end

      it 'refuses a public mutation' do
        perform :execute, query: 'mutation { testPublicMutation { success } }'

        expect(transmissions.last).to include(result: include(errors: include(include(message: 'Access forbidden by TestPublicMutation'))))
      end
    end

    context 'with an own origin' do
      let(:connection_origin) { own_origin }

      it 'runs a public operation' do
        perform :execute, query: '{ testPublicQuery }'

        expect(transmissions.last).to include(result: include(data: include(testPublicQuery: 'public')))
      end
    end
  end
end
