# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'system/examples/settings_tabs_routing_examples'

RSpec.describe 'Manage > Settings > System', type: :system do
  describe 'tab routing' do
    it_behaves_like 'routing settings page tabs', 'system', %w[base services storage]
  end
end
