# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# What is created and who is told is covered by spec/services/service/chat/visitor/start_spec.rb —
#   this covers the GraphQL surface only.
RSpec.describe Gql::Mutations::Chat::Visitor::Start, type: :graphql do
  let(:mutation) do
    <<~GQL
      mutation chatVisitorStart($topicId: Int!, $url: String) {
        chatVisitorStart(topicId: $topicId, url: $url) {
          sessionToken
          position
          errors {
            message
            field
          }
        }
      }
    GQL
  end

  let(:variables) { { topicId: topic.id, url: 'https://website.example.com/pricing' } }

  let(:topic)         { create(:chat) }
  let(:chat_enabled)  { true }
  # What the cable hands over for the widget of a website. No user is logged in anywhere in here.
  let(:context)       { { foreign_origin: true, remote_ip: '203.0.113.5', origin: 'https://website.example.com' } }

  before do
    Setting.set('chat', chat_enabled)

    agent = create(:agent)
    create(:'chat/agent', updated_by: agent, created_by: agent)
    allow(Chat).to receive(:broadcast_agent_state_update)
    allow(Service::GeoIp).to receive(:location)
  end

  it 'returns the token of the new session and the position', :aggregate_failures do
    gql.execute(mutation, variables:, context:)

    expect(gql.result.data).to eq('sessionToken' => Chat::Session.last.session_id, 'position' => 1, 'errors' => nil)
    expect(Chat::Session.last).to have_attributes(chat_id: topic.id, state: 'waiting')
  end

  it 'takes the page from the arguments and the IP address from the context' do
    gql.execute(mutation, variables:, context:)

    expect(Chat::Session.last.preferences).to include('url' => 'https://website.example.com/pricing', 'remote_ip' => '203.0.113.5')
  end

  it 'needs no page' do
    gql.execute(mutation, variables: variables.except(:url), context:)

    expect(gql.result.data).to include('position' => 1)
  end

  context 'with a topic that allows certain websites only' do
    let(:topic) { create(:chat, allowed_websites: 'website.example.com') }

    it 'takes the website from the context' do
      gql.execute(mutation, variables:, context:)

      expect(gql.result.data).to include('position' => 1)
    end

    context 'when the visitor comes from another website' do
      let(:context) { { foreign_origin: true, remote_ip: '203.0.113.5', origin: 'https://other.example.org' } }

      it 'is forbidden and starts nothing', :aggregate_failures do
        gql.execute(mutation, variables:, context:)

        expect(gql.result.error_type).to eq(Exceptions::Forbidden)
        expect(Chat::Session.count).to eq(0)
      end
    end
  end

  context 'with a topic that does not exist' do
    let(:variables) { { topicId: 0 } }

    it 'is not found' do
      gql.execute(mutation, variables:, context:)

      expect(gql.result.error_type).to eq(ActiveRecord::RecordNotFound)
    end
  end

  # The cable has no controller to verify a token with, and outside of tests asking for one fails.
  it 'needs no CSRF token' do
    expect(described_class.requires_csrf_verification).to be(false)
  end

  context 'when the chat feature is switched off' do
    let(:chat_enabled) { false }

    it 'is forbidden and starts nothing', :aggregate_failures do
      gql.execute(mutation, variables:, context:)

      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
      expect(Chat::Session.count).to eq(0)
    end
  end
end
