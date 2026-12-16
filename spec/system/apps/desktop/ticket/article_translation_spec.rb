# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Ticket > Article translation', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:group)    { create(:group) }
  let(:auto)     { false }
  # German as the translation target, not as the interface language: every string this spec clicks
  # and reads is the English source, which a loaded German catalog would replace.
  let(:agent)    { create(:agent, groups: [group], preferences: { content_translation_target_locale: 'de-de', content_translation_auto: auto, content_translation_excluded_languages: excluded_languages }) }
  let(:excluded_languages) { [] }
  let(:ticket)             { create(:ticket, group:) }
  let(:locale)             { Locale.find_by(locale: 'de-de') }
  let(:articles)           { [create(:ticket_article, ticket:, body: 'Hello world.', content_type: 'text/plain'), create(:ticket_article, ticket:, body: 'How are you?', content_type: 'text/plain')] }

  # Stored translations, so the round trip does not depend on a translation service answering.
  def store_translations
    translations = ['Hallo Welt.', 'Wie geht es dir?']
    articles.each_with_index do |article, index|
      translation = translations[index] || "Übersetzter Beitrag #{index + 1}"
      Service::ContentTranslation::StoredTranslation.save(
        object:      article,
        locale:,
        content:     article.body,
        html:        false,
        backend:     'ai',
        translation:,
      )
    end
  end

  # What a context changes on the system before the agent opens the ticket.
  def before_opening_ticket; end

  before do
    allow(AI::Provider::ZammadAI).to receive(:ping!).and_return(true)

    setup_ai_provider
    setup_content_translation
    Setting.set('content_translation_ticket_article_auto', true)
    Setting.set('language_detection_article', 'cld') if excluded_languages.present?

    store_translations
    before_opening_ticket

    open_desktop_ticket(ticket)
  end

  # The article texts switch between the original and the translation, so articles are found by
  #   their position.
  def article_at(index)
    main_content.get_by_role('article').filter(has: page.get_by_role('button', name: 'Action menu button')).nth(index)
  end

  def open_translation_menu(trigger = 'Translation to Deutsch - German')
    content_header.get_by_role('button', name: trigger, exact: true).click
  end

  def translate_all_switch
    page.get_by_role('switch', name: 'Translate all articles', exact: true)
  end

  def article_button(article, name)
    article.get_by_role('button', name:, exact: true)
  end

  context 'when an article arrives with the mode on', performs_jobs: true do
    before do
      allow_any_instance_of(AI::Provider::ZammadAI).to receive(:ask).and_return('Gibt es etwas Neues?')
    end

    it 'translates it without the agent doing anything' do
      open_translation_menu
      translate_all_switch.click

      expect(main_content).to contain_text('Hallo Welt.')

      wait_for_subscription_start('ticketArticleUpdates', entity: ticket)

      perform_enqueued_jobs(only: ContentTranslationJob) do
        create(:ticket_article, ticket:, body: 'Anything new?', content_type: 'text/plain')

        expect(main_content).to contain_text('Gibt es etwas Neues?')
      end
    end
  end

  # The browser specs run without WebMock, so the clients are stubbed instead of their endpoints.
  {
    'deepl'           => { client: DeepL::Client, config: { 'api_key' => 'secret-key', 'tier' => 'free' } },
    'libre_translate' => { client: LibreTranslate::Client, config: { 'url' => 'https://translate.example.com' } },
  }.each do |provider, service|
    context "with #{provider} as the active provider", performs_jobs: true do
      define_method(:before_opening_ticket) do
        # Like the clients, one translation per given text: the backends send a list with the subject.
        allow_any_instance_of(service[:client]).to receive(:translate) do |_client, text:, **|
          text.is_a?(Array) ? text.map { 'Übersetzt.' } : 'Übersetzt.'
        end
        allow_any_instance_of(LibreTranslate::Client).to receive(:languages).and_return(%w[en de])

        Setting.set("content_translation_#{provider}_config", service[:config], validate: false)
        Setting.set('content_translation_provider', provider)
      end

      it 'translates the articles through it' do
        perform_enqueued_jobs(only: ContentTranslationJob) do
          open_translation_menu
          translate_all_switch.click

          expect(main_content).to contain_text('Übersetzt.')
        end
      end
    end
  end

  context 'with a translation started elsewhere', performs_jobs: true do
    let(:pending_article) { create(:ticket_article, ticket:, body: 'Anything new?', content_type: 'text/plain') }

    # As in a second tab: nothing about the request lives in the agent's page.
    def before_opening_ticket
      allow_any_instance_of(AI::Provider::ZammadAI).to receive(:ask).and_return('Gibt es etwas Neues?')

      ContentTranslationJob.perform_later(pending_article, 'de-de', service: 'Service::ContentTranslation::TicketArticle')
    end

    it 'shows it as running on the original, and resolves it without switching the article' do
      article = article_at(2)
      toggle  = article_button(article, 'Translate article')

      # The visible progress is hidden from assistive technology, which hears the status instead.
      #   Both carry the same text, so only its data-test-id tells the visible one apart.
      progress = article.locator('[data-test-id="article-translation-progress"]')

      expect(article.get_by_role('status')).to have_text('Translation in progress…')
      expect(progress).to be_visible
      expect(progress).to have_text('Translation in progress…')
      expect(toggle).to have_attribute('aria-disabled', 'true')
      expect(toggle).to have_attribute('aria-busy', 'true')
      expect(article).to contain_text('Anything new?')

      perform_enqueued_jobs(only: ContentTranslationJob)

      expect(progress).to have_count(0)
      expect(article).to not_contain_text('Translation in progress…')
      expect(article).to contain_text('Anything new?')

      toggle.click

      expect(article).to contain_text('Gibt es etwas Neues?')
    end
  end

  context 'with the personal setting already on' do
    let(:auto) { true }

    it 'translates the ticket on opening it' do
      expect(article_at(0)).to contain_text('Hallo Welt.')
      expect(article_at(1)).to contain_text('Wie geht es dir?')
    end

    it 'shows the switch as on' do
      open_translation_menu('All articles translated to Deutsch - German')

      expect(translate_all_switch).to have_attribute('aria-checked', 'true')
    end
  end

  context 'with a language the agent reads in the original' do
    let(:auto)               { true }
    let(:excluded_languages) { %w[en] }

    # Detection runs on create and would replace the language the example needs.
    let(:articles) do
      { 'en' => 'Hello world.', 'fr' => 'How are you?' }.map do |language, body|
        create(:ticket_article, ticket:, body:, content_type: 'text/plain').tap do |article|
          article.update!(detected_language: language)
        end
      end
    end

    it 'keeps that article in its original, and translates it on request' do
      article = article_at(0)

      expect(article_at(1)).to contain_text('Wie geht es dir?')
      expect(article).to contain_text('Hello world.')
      expect(article).to contain_text('Not translated due to your preferences.')

      article_button(article, 'Translate article').click

      expect(article).to contain_text('Hallo Welt.')
      expect(article).to not_contain_text('Not translated due to your preferences.')
    end
  end

  context 'with older articles outside the initial page' do
    let(:auto)     { true }
    let(:articles) { create_list(:ticket_article, 30, ticket:, body: 'Hello world.', content_type: 'text/plain') }

    it 'translates the older page and preserves an individual original override' do
      first_article = article_at(0)

      expect(first_article).to contain_text('Hallo Welt.')
      expect(main_content).to not_contain_text('Übersetzter Beitrag 6')

      article_button(first_article, 'Show original').click
      expect(first_article).to contain_text('Hello world.')

      main_content.get_by_role('button', name: 'Load 5 more', exact: true).click

      expect(main_content).to contain_text('Übersetzter Beitrag 6')
      expect(first_article).to contain_text('Hello world.')
      expect(first_article).to not_contain_text('Hallo Welt.')
    end
  end

  context 'with an email article that has a subject' do
    let(:article)  { article_at(0) }
    let(:articles) { [create(:ticket_article, :inbound_email, ticket:, subject: 'Question about the world', body: 'Hello world.', content_type: 'text/plain')] }

    def store_translations
      Service::ContentTranslation::StoredTranslation.save(
        object:             articles.first,
        locale:,
        content:            articles.first.body,
        html:               false,
        backend:            'ai',
        translation:        'Hallo Welt.',
        extra_texts:        { subject: articles.first.subject },
        extra_translations: { subject: 'Frage zur Welt' },
      )
    end

    # A click on the article body shows its meta information, with the subject.
    def show_article_details
      article.get_by_role('article').click
    end

    it 'switches the subject together with the body' do
      show_article_details

      expect(article).to contain_text('Question about the world')

      article_button(article, 'Translate article').click

      expect(article).to contain_text('Frage zur Welt')
      expect(article).to contain_text('Hallo Welt.')
      expect(article).to not_contain_text('Question about the world')

      article_button(article, 'Show original').click

      expect(article).to contain_text('Question about the world')
      expect(article).to contain_text('Hello world.')
    end

    it 'translates the subject with the whole ticket' do
      open_translation_menu
      translate_all_switch.click

      expect(article).to contain_text('Hallo Welt.')

      show_article_details

      expect(article).to contain_text('Frage zur Welt')
    end

    context 'with the subject field in the reply' do
      def before_opening_ticket
        Setting.set('ui_ticket_zoom_article_email_subject', true)
      end

      it 'replies to the translated article with the original subject' do
        article_button(article, 'Translate article').click

        expect(article).to contain_text('Hallo Welt.')

        article_button(article, 'Reply').click

        expect(page.get_by_label('Subject', exact: true)).to have_value('Question about the world')
      end
    end
  end

  it 'translates the whole ticket and returns it to its originals' do
    open_translation_menu
    translate_all_switch.click

    expect(article_at(0)).to contain_text('Hallo Welt.')
    expect(article_at(1)).to contain_text('Wie geht es dir?')

    translate_all_switch.click

    expect(article_at(0)).to contain_text('Hello world.')
    expect(article_at(1)).to contain_text('How are you?')
  end

  context 'when replying to an article displayed translated' do
    let(:article)    { article_at(1) }
    let(:hint)       { 'The original message was written in another language.' }
    let(:hint_alert) { field('Text').get_by_role('alert').filter(has: visible_text(hint)) }

    # The reply form already open shows the same hint for another article, so wait until it answers this one.
    def reply_to(article)
      article_button(article, 'Reply').click
      wait_for_test_flag('ticket-article-reply.settled')
    end

    def reply_to_translated(article, translation)
      article_button(article, 'Translate article').click
      expect(article).to contain_text(translation)

      reply_to(article)
    end

    it 'shows the hint in the reply form until the article shows its original again' do
      reply_to_translated(article, 'Wie geht es dir?')

      expect(hint_alert).to be_visible

      article_button(article, 'Show original').click

      expect(article).to contain_text('How are you?')
      expect(field('Text')).to not_contain_text(hint)
    end

    it 'keeps a dismissed hint away when the article is translated again during that reply' do
      reply_to_translated(article, 'Wie geht es dir?')

      hint_alert.get_by_role('button', name: 'Dismiss alert', exact: true).click

      expect(field('Text')).to not_contain_text(hint)

      article_button(article, 'Show original').click
      expect(article).to contain_text('How are you?')

      article_button(article, 'Translate article').click
      expect(article).to contain_text('Wie geht es dir?')

      expect(field('Text')).to not_contain_text(hint)
    end

    it 'shows a dismissed hint again for a reply to the article after a reply to another translated one' do
      reply_to_translated(article, 'Wie geht es dir?')

      hint_alert.get_by_role('button', name: 'Dismiss alert', exact: true).click

      expect(field('Text')).to not_contain_text(hint)

      reply_to_translated(article_at(0), 'Hallo Welt.')

      expect(hint_alert).to be_visible

      reply_to(article)

      expect(hint_alert).to be_visible
    end
  end

  context 'when the agent is outside the configured roles' do
    def before_opening_ticket
      Setting.set('content_translation_ticket_article_auto_role_ids', [create(:role).id])
    end

    it 'offers the target language without the switch' do
      open_translation_menu

      expect(page.get_by_role('heading', name: 'Target language', exact: true)).to be_visible
      expect(translate_all_switch).to have_count(0)
    end
  end

  # The agent's auto preference and language detection on, German stored: only the settings keep the feature away.
  context 'with translation switched off' do
    let(:auto)               { true }
    let(:excluded_languages) { %w[en] }

    def before_opening_ticket
      unset_content_translation
      Setting.set('content_translation_ticket_article_auto', false)
    end

    it 'shows no trace of the feature' do
      article = article_at(0)

      expect(article).to contain_text('Hello world.')
      expect(article).to not_contain_text('Hallo Welt.')
      expect(content_header.get_by_role('button', name: %r{^(Translation to|All articles translated to) })).to have_count(0)
      expect(article_button(article, 'Translate article')).to have_count(0)
    end

    it 'leaves an arriving article alone' do
      wait_for_subscription_start('ticketArticleUpdates', entity: ticket)

      create(:ticket_article, ticket:, body: 'Anything new?', content_type: 'text/plain')

      article = article_at(2)

      expect(article).to contain_text('Anything new?')
      expect(article).to not_contain_text('Translation in progress…')
      expect(article_button(article, 'Translate article')).to have_count(0)
    end

    it 'offers no translation preferences' do
      open_desktop('/personal-setting/locale')

      expect(main_content).to contain_text('User interface language')
      expect(main_content).to not_contain_text('Languages you understand')
    end
  end
end
