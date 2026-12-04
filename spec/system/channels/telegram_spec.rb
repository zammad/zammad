# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Manage > Channels > Telegram', integration: true, required_envs: %w[TELEGRAM_TOKEN], retry: 5, retry_wait: 30.seconds, type: :system do
  before do
    Setting.set('fqdn', 'example.com')
    Setting.set('http_type', 'https')

    visit '/#channels/telegram'
  end

  it 'does connect and add the token' do
    click '.js-new'

    in_modal do
      fill_in 'api_token', with: ENV['TELEGRAM_TOKEN']
      fill_in 'welcome', with: 'hii'
      fill_in 'goodbye', with: 'cyaa'

      click_on 'Submit'
    end

    expect(page).to have_text('ZammadCIBot')
  end
end
