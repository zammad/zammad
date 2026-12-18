# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Types
  class UserSessionType < Gql::Types::BaseObject
    description 'Stored session of a user'

    field :last_active_at, GraphQL::Types::ISO8601DateTime, null: false
    field :browser, String
    field :os, String
    field :location, String
  end
end
