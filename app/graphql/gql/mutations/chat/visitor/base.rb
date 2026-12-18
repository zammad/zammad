# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Mutations
  # Sent by the chat widget from the website of the visitor, which has no CSRF token of Zammad.
  class Chat::Visitor::Base < BaseMutation
    allow_foreign_origin_access!
    skip_csrf_verification!
    requires_enabled_setting 'chat'
  end
end
