# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

RSpec.configure do |config|
  config.before(:each, browser_app: true) do |example|
    # check if system should get set up
    next if !example.metadata.fetch(:set_up, true)

    # check if system is already set up and perform setup via auto_wizard if needed
    Rake::Task['zammad:setup:auto_wizard'].execute if !Setting.get('system_init_done')

    # The wizard used to run in every legacy example and left the admin as current user for
    #   the authenticated_as block (user_info.rb resets it only after this hook).
    UserInfo.current_user_id = User.find_by(login: 'admin@example.com')&.id if example.metadata[:type] == :system

    # skip intro/clues for created agents/admins
    %w[admin@example.com agent1@example.com].each do |login|
      user = User.find_by(login: login)
      next if user.nil?

      user.preferences[:intro]                    = true
      user.preferences[:keyboard_shortcuts_clues] = true
      user.save!
    end
  end
end
