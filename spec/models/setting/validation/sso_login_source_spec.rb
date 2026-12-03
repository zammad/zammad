# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Setting::Validation::SsoLoginSource do
  let(:setting_name) { 'auth_sso_login_source' }

  context 'when value is a known source' do
    it 'does not raise an error' do
      expect { Setting.set(setting_name, 'x_forwarded_user_header') }.not_to raise_error
    end
  end

  context 'when value is any' do
    it 'does not raise an error' do
      expect { Setting.set(setting_name, 'any') }.not_to raise_error
    end
  end

  context 'when value is unknown' do
    it 'raises an error' do
      expect { Setting.set(setting_name, 'HTTP_X_USER') }
        .to raise_error(ActiveRecord::RecordInvalid, "Validation failed: 'HTTP_X_USER' is not a valid SSO login source.")
    end
  end
end
