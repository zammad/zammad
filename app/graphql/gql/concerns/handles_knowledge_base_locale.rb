# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Shared helpers for the knowledge base browsing queries: resolve the single
#   active knowledge base and the locale to render titles in. The resolved
#   locale is stored in the GraphQL context so the object types can localize
#   their `title` fields.
module Gql::Concerns::HandlesKnowledgeBaseLocale
  extend ActiveSupport::Concern

  private

  # Store the locale a browse query renders in. Only the active knowledge base is browsable, so a
  #   record loaded by GID cannot expose content of an inactive one. Raises when none is active.
  #
  # An answer opened directly is not gated by the browsed locale, unlike a listing or a search:
  #   whoever may read it gets its fallback translation where the locale has none, and is told so
  #   by the client.
  def store_active_knowledge_base_locale(locale_code)
    knowledge_base = ::KnowledgeBase.active.first!

    store_knowledge_base_locale(knowledge_base, locale_code)

    knowledge_base
  end

  # The type-level authorization lets a reader load any category. A listing shows them only the ones
  #   holding something they may read, so no other one can be opened by URL, used as a search scope
  #   or asked for its answers. In any locale: one that has nothing of it is an empty listing.
  def authorize_browsable_knowledge_base_category!(category)
    return if category.nil? || category.visible_to_user?(context.current_user)

    raise Exceptions::Forbidden, "Category #{category.id} holds nothing the user may read"
  end

  # Resolve the knowledge base a search runs in, store the locale it renders in, and enforce that
  #   the scope category may be browsed.
  def resolve_searchable_knowledge_base(category, locale_code)
    # There is at most one knowledge base, so a scope category can belong to no other one and
    #   there is nothing to derive from it.
    knowledge_base = store_active_knowledge_base_locale(locale_code)

    authorize_browsable_knowledge_base_category!(category)

    knowledge_base
  end

  # The explicitly requested locale wins; otherwise fall back to the user's
  #   preferred locale (::KnowledgeBase::Locale.preferred already falls back to
  #   the primary/first locale). Authentication is required, so a user is present.
  def resolve_knowledge_base_locale(knowledge_base, locale_code)
    return if knowledge_base.nil?

    if locale_code.present?
      via_code = knowledge_base.kb_locales.joins(:system_locale).find_by(locales: { locale: locale_code })
      return via_code if via_code
    end

    ::KnowledgeBase::Locale.preferred(context.current_user, knowledge_base)
  end

  # Scoped to the current field's subtree, so aliased queries with different
  #   locales in one document cannot clobber each other.
  def store_knowledge_base_locale(knowledge_base, locale_code)
    context.scoped_set!(:knowledge_base_locale, resolve_knowledge_base_locale(knowledge_base, locale_code))
  end
end
