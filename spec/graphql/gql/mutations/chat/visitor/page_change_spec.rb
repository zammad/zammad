# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# What the agent is told is covered by spec/services/service/chat/visitor/page_change_spec.rb —
#   this covers the GraphQL surface only.
RSpec.describe Gql::Mutations::Chat::Visitor::PageChange, type: :graphql do
  let(:mutation) do
    <<~GQL
      mutation chatVisitorPageChange($sessionToken: String!, $url: String!) {
        chatVisitorPageChange(sessionToken: $sessionToken, url: $url) {
          success
          errors {
            message
            field
          }
        }
      }
    GQL
  end

  let(:variables) { { sessionToken: session_token, url: 'https://website.example.com/contact' } }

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

  it 'succeeds for the session named by its token' do
    gql.execute(mutation, variables:, context:)

    expect(gql.result.data).to eq('success' => true, 'errors' => nil)
  end

  it 'tells when the page is no web address' do
    gql.execute(mutation, variables: variables.merge(url: 'javascript:alert(1)'), context:)

    expect(gql.result.data).to eq('success' => false, 'errors' => nil)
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
