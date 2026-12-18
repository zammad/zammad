# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# What is stored and delivered is covered by spec/services/service/chat/visitor/message_add_spec.rb —
#   this covers the GraphQL surface only.
RSpec.describe Gql::Mutations::Chat::Visitor::MessageAdd, type: :graphql do
  let(:mutation) do
    <<~GQL
      mutation chatVisitorMessageAdd($sessionToken: String!, $content: String!) {
        chatVisitorMessageAdd(sessionToken: $sessionToken, content: $content) {
          message {
            content
            createdAt
            fromAgent
          }
          errors {
            message
            field
          }
        }
      }
    GQL
  end

  let(:content)   { '<b>Hello</b><script>alert(1)</script>' }
  let(:variables) { { sessionToken: session_token, content: } }

  let(:topic)         { create(:chat) }
  let(:agent)         { create(:agent) }
  let(:chat_enabled)  { true }
  let(:session)       { create(:'chat/session', chat: topic, state: 'running', user: agent, preferences: { participants: [] }) }
  let(:session_token) { session.session_id }
  # What the cable hands over for the widget of a website. No user is logged in anywhere in here.
  let(:context)       { { foreign_origin: true, remote_ip: '203.0.113.5', origin: 'https://website.example.com' } }

  before do
    Setting.set('chat', chat_enabled)
  end

  it 'returns the written message as stored', :aggregate_failures do
    gql.execute(mutation, variables:, context:)

    message = session.messages.last

    expect(gql.result.data).to eq(
      'message' => { 'content' => '<b>Hello</b>', 'createdAt' => message.created_at.iso8601, 'fromAgent' => false },
      'errors'  => nil,
    )
  end

  context 'without content' do
    let(:content) { ' ' }

    it 'returns a user error' do
      gql.execute(mutation, variables:, context:)

      expect(gql.result.data).to eq('message' => nil, 'errors' => [{ 'message' => 'The message must not be empty.', 'field' => nil }])
    end
  end

  context 'with a token that names no open session' do
    let(:session_token) { gql.id(session) }

    it 'is not found' do
      gql.execute(mutation, variables:, context:)

      expect(gql.result.error).to include('message' => 'Could not find the chat session.', 'extensions' => include('type' => 'ActiveRecord::RecordNotFound'))
    end
  end

  # The cable has no controller to verify a token with, and outside of tests asking for one fails.
  it 'needs no CSRF token' do
    expect(described_class.requires_csrf_verification).to be(false)
  end

  context 'when the chat feature is switched off' do
    let(:chat_enabled) { false }

    it 'is forbidden' do
      gql.execute(mutation, variables:, context:)

      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end
end
