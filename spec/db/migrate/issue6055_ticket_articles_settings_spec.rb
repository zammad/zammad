# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Issue6055TicketArticlesSettings, type: :db_migration do
  let(:composer_setting_names) do
    %w[
      ui_ticket_zoom_article_note_new_internal
      ui_ticket_zoom_article_visibility_confirmation_dialog
      ui_ticket_zoom_article_email_subject
      ui_ticket_zoom_article_email_full_quote
      ui_ticket_zoom_article_email_full_quote_header
    ]
  end
  let(:composer_settings)            { Setting.where(name: composer_setting_names) }
  let(:language_detection_setting)   { Setting.find_by(name: 'language_detection_article') }

  before do
    composer_settings.each do |setting|
      setting.update!(area: 'UI::TicketZoom', preferences: setting.preferences.merge(permission: ['admin.ui']))
    end
    composer_settings.find_by(name: 'ui_ticket_zoom_article_visibility_confirmation_dialog').tap do |setting|
      setting.update!(preferences: setting.preferences.merge(prio: 100))
    end

    language_detection_setting.update!(
      title:       'Language Detection Service',
      area:        'Ticket::LanguageDetection',
      preferences: { authentication: true },
    )

    migrate
  end

  it 'moves the composer settings to the articles area of the ticket settings', :aggregate_failures do
    composer_settings.each do |setting|
      expect(setting.reload.area).to eq('Ticket::Articles')
      expect(setting.preferences[:permission]).to eq(['admin.ticket'])
    end
  end

  it 'gives every composer setting a priority of its own' do
    prios = composer_setting_names.map { |name| Setting.find_by(name: name).preferences[:prio] }

    expect(prios).to eq([100, 110, 200, 220, 240])
  end

  it 'moves the language detection setting next to them', :aggregate_failures do
    language_detection_setting.reload

    expect(language_detection_setting.area).to eq('Ticket::Articles')
    expect(language_detection_setting.title).to eq('Article - language detection service')
    expect(language_detection_setting.preferences).to include(prio: 150, permission: ['admin.ticket'])
  end

  it 'keeps serving the language detection setting to logged-in clients' do
    expect(language_detection_setting.reload.preferences).to include(authentication: true)
  end
end
