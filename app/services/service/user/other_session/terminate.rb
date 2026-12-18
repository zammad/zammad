# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::User::OtherSession::Terminate < Service::Base
  requires_current_user!

  attr_reader :current_session_id

  def initialize(current_session_id:)
    @current_session_id = current_session_id
  end

  def execute
    current_user.terminate_other_sessions(current_session_id)
  end
end
