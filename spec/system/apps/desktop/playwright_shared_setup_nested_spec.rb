# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The setup shared by native examples (spec/support/playwright/shared_setup.rb): nothing ends it
#   between the groups inside a group of another kind, so a native group there sets up in every
#   example.
RSpec.describe 'Playwright support > Shared setup inside another group', order: :defined do
  def set_up?
    Setting.get('system_init_done') && User.exists?(login: 'admin@example.com')
  end

  context 'with a native group', app: :desktop_view, authenticated_as: false, type: :playwright do
    it 'is set up' do
      expect(set_up?).to be true
    end
  end

  context 'with a group after it' do
    set_up_in_context = nil

    before(:context) do # rubocop:disable RSpec/BeforeAfterAll
      set_up_in_context = set_up?
    end

    it 'sees no setup in its context hooks' do
      expect(set_up_in_context).to be false
    end
  end
end
