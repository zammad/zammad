# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The behaviour is covered by spec/services/service/user/access_token/exists_spec.rb.
RSpec.describe Gql::Queries::User::Current::AccessToken::Exists, type: :graphql do
  let(:query) do
    <<~QUERY
      query userCurrentAccessTokenExists {
        userCurrentAccessTokenExists
      }
    QUERY
  end

  context 'when authorized', authenticated_as: :user do
    let(:user) { create(:agent) }

    it 'returns the answer of the service' do
      allow(Service::User::AccessToken::Exists)
        .to receive(:execute)
        .and_return(true)

      gql.execute(query)

      expect(gql.result.data).to be(true)
    end

    context 'without the permission to manage tokens' do
      let(:user) { create(:agent, roles: [create(:role, permission_names: %w[ticket.agent user_preferences.password])]) }

      before { create(:token, user: user) }

      it 'returns the answer' do
        gql.execute(query)

        expect(gql.result.data).to be(true)
      end
    end

    context 'without the permission to change the password' do
      let(:user) { create(:agent, roles: [create(:role, permission_names: %w[ticket.agent])]) }

      it 'returns an error' do
        gql.execute(query)

        expect(gql.result.error_message)
          .to include('Access forbidden by Gql::Queries::User::Current::AccessToken::Exists')
      end
    end
  end

  context 'when unauthenticated' do
    before do
      gql.execute(query)
    end

    it_behaves_like 'graphql responds with error if unauthenticated'
  end
end
