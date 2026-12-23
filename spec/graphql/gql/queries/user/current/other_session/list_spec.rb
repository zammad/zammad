# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# What is read from a session is covered in spec/services/service/user/other_session/list_spec.rb.
RSpec.describe Gql::Queries::User::Current::OtherSession::List, type: :graphql do
  let(:agent)          { create(:agent) }
  let(:sid)            { Rack::Session::SessionId.new(SecureRandom.hex(16)) }
  let(:context_sid)    { sid }
  let(:last_active_at) { 1.hour.ago.change(usec: 0) }
  let(:query) do
    <<~QUERY
      query userCurrentOtherSessionList {
        userCurrentOtherSessionList {
          lastActiveAt
          browser
          os
          location
        }
      }
    QUERY
  end

  before do
    create(:active_session, session_id: sid.private_id, user: agent)
    create(:active_session, data: {
             'user_id'    => agent.id,
             'ping'       => last_active_at.iso8601,
             'user_agent' => 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:120.0) Gecko/20100101 Firefox/120.0',
             'geo'        => { 'country_name' => 'Germany', 'city_name' => 'Berlin' },
           })

    gql.execute(query, context: { sid: context_sid })
  end

  it_behaves_like 'graphql responds with error if unauthenticated'

  context 'when user is authenticated, but has no permission', authenticated_as: :agent do
    let(:agent) { create(:agent, roles: []) }

    it 'returns an error' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
    end
  end

  context 'when user is authenticated', authenticated_as: :agent do
    # Pins the form the session id reaches the service in: a wrong one would list the current session.
    it 'returns the other session only' do
      expect(gql.result.data).to eq([{
                                      'lastActiveAt' => last_active_at.iso8601,
                                      'browser'      => 'Firefox',
                                      'os'           => 'Mac',
                                      'location'     => 'Germany, Berlin',
                                    }])
    end

    # The web socket channel passes the public id as a plain string.
    context 'when the session id is a plain string' do
      let(:context_sid) { sid.public_id }

      it 'returns the other session only' do
        expect(gql.result.data).to contain_exactly(include('browser' => 'Firefox'))
      end
    end

    context 'when the request limit is exceeded', :rack_attack do
      it 'returns an error' do
        10.times { gql.execute(query, context: { sid: context_sid }) }

        expect(gql.result.error_message).to eq('The request limit for this operation was exceeded.')
      end
    end
  end
end
