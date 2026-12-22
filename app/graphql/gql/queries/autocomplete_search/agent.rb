# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  class AutocompleteSearch::Agent < AutocompleteSearch::User

    description 'Search for agents'

    def find_users(query:, limit:, organization: nil)
      ::User.search(
        query:,
        limit:,
        current_user:    context.current_user,
        permissions:     ['ticket.agent'],
        organization_id: organization&.id,
      )
    end
  end
end
