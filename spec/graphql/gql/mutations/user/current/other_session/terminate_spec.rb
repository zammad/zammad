# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# What is terminated is covered in spec/services/service/user/other_session/terminate_spec.rb.
RSpec.describe Gql::Mutations::User::Current::OtherSession::Terminate, type: :graphql do
  let(:agent)       { create(:agent) }
  let(:sid)         { Rack::Session::SessionId.new(SecureRandom.hex(16)) }
  let(:context_sid) { sid }
  let(:mutation) do
    <<~MUTATION
      mutation userCurrentOtherSessionTerminate {
        userCurrentOtherSessionTerminate {
          success
          errors {
            message
            field
          }
        }
      }
    MUTATION
  end

  let!(:current_session) { create(:active_session, user: agent, session_id: sid.private_id) }
  let!(:other_session)   { create(:active_session, user: agent) }

  before { gql.execute(mutation, context: { sid: context_sid }) }

  it_behaves_like 'graphql responds with error if unauthenticated'

  context 'when user is authenticated, but has no permission', authenticated_as: :agent do
    let(:agent) { create(:agent, roles: [create(:role, permission_names: 'ticket.agent')]) }

    it 'returns an error' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end

  context 'when user is authenticated', authenticated_as: :agent do
    # Pins the form the session id reaches the service in: a wrong one would end the current session as well.
    it 'keeps only the current session', :aggregate_failures do
      expect(gql.result.data).to eq({ 'success' => true, 'errors' => nil })
      expect(Session).to exist(current_session.id)
      expect(Session).not_to exist(other_session.id)
    end

    # The web socket channel passes the public id as a plain string.
    context 'when the session id is a plain string' do
      let(:context_sid) { sid.public_id }

      it 'keeps only the current session', :aggregate_failures do
        expect(Session).to exist(current_session.id)
        expect(Session).not_to exist(other_session.id)
      end
    end

    context 'when the request limit is exceeded', :rack_attack do
      it 'returns an error' do
        10.times { gql.execute(mutation, context: { sid: context_sid }) }

        expect(gql.result.error_message).to eq('The request limit for this operation was exceeded.')
      end
    end
  end
end
