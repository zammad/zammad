# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Gql::Queries
  class KnowledgeBase::Answers < BaseQuery
    include Gql::Concerns::HandlesKnowledgeBaseLocale

    description 'Fetch the paginated answers directly below a knowledge base category'

    argument :category_id, GraphQL::Types::ID, loads: Gql::Types::KnowledgeBase::CategoryType, description: 'Category whose answers to list'
    argument :locale, String, required: false, description: 'System locale code used to resolve titles'
    # Ordering only, like the sibling argument on Gql::Queries::KnowledgeBase::CategorySubcategories:
    #   the connection holds the same answers either way, and asking the backend rather than sorting
    #   a page client-side is also the only way to preview a mode without paging wrongly.
    argument :sorting_mode, Gql::Types::Enum::KnowledgeBase::SortingModeType, required: false, description: 'Order the answers in this mode instead of the category\'s stored `answerSortingMode`'

    type Gql::Types::KnowledgeBase::AnswerType.connection_type, null: false

    def resolve(category:, locale: nil, sorting_mode: nil)
      store_active_knowledge_base_locale(locale)
      authorize_browsable_knowledge_base_category!(category)

      ::Service::KnowledgeBase::Answers
        .with_current_user(context.current_user)
        .execute(category:, locale: context[:knowledge_base_locale], sorting_mode:)
    end
  end
end
