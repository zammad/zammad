# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class Controllers::AI::Analytics::DownloadsControllerPolicy < Controllers::ApplicationControllerPolicy
  default_permit!('admin.ai_feedback_logs')
end
