# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::User::AccessToken::Exists do
  subject(:service_result) { described_class.with_current_user(user).execute }

  let(:user) { create(:user) }

  before { create(:token) }

  it 'tells that the user has no token' do
    expect(service_result).to be(false)
  end

  context 'with a persistent api token of the user' do
    before { create(:token, user: user) }

    it 'tells that the user has a token' do
      expect(service_result).to be(true)
    end
  end

  context 'with tokens of the user that are no personal access tokens' do
    before do
      create(:token, user: user, persistent: false)
      create(:token, user: user, action: :nonapi)
    end

    it 'tells that the user has no token' do
      expect(service_result).to be(false)
    end
  end

  context 'when the user has lost the permission to manage tokens' do
    let(:user) { create(:agent, roles: [create(:role, permission_names: %w[ticket.agent user_preferences.password])]) }

    before { create(:token, user: user) }

    it 'tells that the user has a token' do
      expect(service_result).to be(true)
    end
  end
end
