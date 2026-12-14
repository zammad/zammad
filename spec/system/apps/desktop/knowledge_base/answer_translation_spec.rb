# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Knowledge Base > Answer without a translation', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:agent) { create(:agent, roles: [Role.find_by(name: 'Agent'), role]) }

  let!(:knowledge_base)     { create(:knowledge_base) }
  let!(:alternative_locale) { create(:knowledge_base_locale, knowledge_base:, system_locale: Locale.find_by(locale: 'lt')) }
  let!(:category)           { create(:knowledge_base_category, knowledge_base:) }
  let!(:answer)             { create(:knowledge_base_answer, :published, category:) }

  let(:locale)       { knowledge_base.kb_locales.first.system_locale.locale }
  let(:answer_title) { answer.translations.first.title }

  # Through the locale selector, which offers every locale of the knowledge base whatever the
  #   answer is translated to.
  def switch_to_alternative_locale
    open_desktop("/knowledge-base/locale/#{locale}/answer/#{answer.id}")

    main_content.get_by_role('button', name: 'Change language').click
    page.get_by_text(alternative_locale.system_locale.name, exact: true).click

    expect(page).to have_url(%r{/desktop/knowledge-base/locale/lt/answer/#{answer.id}$})
  end

  context 'with reader access' do
    let(:role) { create(:role, permission_names: %w[knowledge_base.reader]) }

    it 'shows the answer in the fallback locale with a note' do
      switch_to_alternative_locale

      expect(main_content).to contain_text(answer_title)
      expect(main_content).to contain_text('Not available in selected language')
      expect(main_content).to not_contain_text('No translation available for this locale')
    end

    # The category holds nothing in the browsed locale. It opens all the same, and says so.
    it 'leads from the breadcrumb to the category, which is empty in the browsed locale' do
      switch_to_alternative_locale

      main_content.get_by_role('link', name: category.translations.first.title).click

      expect(page).to have_url(%r{/desktop/knowledge-base/locale/lt/category/#{category.id}$})
      expect(main_content).to contain_text('This category has no content in the selected language.')
      expect(main_content).to not_contain_text(answer_title)
    end
  end

  context 'with editor access' do
    let(:role) { create(:role, permission_names: %w[knowledge_base.editor]) }

    it 'shows the answer in the fallback locale with a warning' do
      switch_to_alternative_locale

      expect(main_content).to contain_text(answer_title)
      expect(main_content).to contain_text('No translation available for this locale')
      expect(main_content).to not_contain_text('Not available in selected language')
    end
  end
end
