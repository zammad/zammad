# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class Controllers::ChannelsAdmin::MicrosoftGraphControllerPolicy < Controllers::ApplicationControllerPolicy
  default_permit!('admin.channel_microsoft_graph')
end
