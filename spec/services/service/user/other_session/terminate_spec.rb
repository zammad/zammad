# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# Which sessions count as the other ones, and the connections they hold, is covered in
#   spec/models/user/terminates_sessions_spec.rb.
RSpec.describe Service::User::OtherSession::Terminate do
  subject(:service_result) do
    described_class.with_current_user(user).execute(current_session_id: current_session.session_id)
  end

  let(:user)            { create(:agent) }
  let(:current_session) { create(:active_session, user: user) }

  it 'requires a current user' do
    expect { described_class.execute(current_session_id: current_session.session_id) }
      .to raise_error(%r{Current user is required})
  end

  context 'with another session' do
    let!(:other_session) { create(:active_session, user: user) }

    before { service_result }

    it 'destroys the other session' do
      expect(Session).not_to exist(other_session.id)
    end

    it 'keeps the current session' do
      expect(Session).to exist(current_session.id)
    end
  end

  # The access of an application is no session and stays.
  it 'keeps the access of an application' do
    application = Doorkeeper::Application.create!(name: 'Example App', redirect_uri: 'https://localhost', scopes: '')
    token       = Doorkeeper::AccessToken.create!(application:, resource_owner_id: user.id, scopes: '')

    expect { service_result }.not_to change { token.reload.revoked? }.from(false)
  end
end
