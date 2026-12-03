# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Issue6055TicketArticlesSettings < ActiveRecord::Migration[8.1]
  SETTINGS = {
    'ui_ticket_zoom_article_note_new_internal'              => {},
    'ui_ticket_zoom_article_visibility_confirmation_dialog' => { prio: 110 },
    'language_detection_article'                            => { prio: 150, title: 'Article - language detection service' },
    'ui_ticket_zoom_article_email_subject'                  => {},
    'ui_ticket_zoom_article_email_full_quote'               => {},
    'ui_ticket_zoom_article_email_full_quote_header'        => {},
  }.freeze

  def change
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    SETTINGS.each do |name, changes|
      setting = Setting.find_by(name: name)
      next if !setting

      setting.area = 'Ticket::Articles'
      setting.title = changes[:title] if changes[:title]
      setting.preferences[:permission] = ['admin.ticket']
      setting.preferences[:prio] = changes[:prio] if changes[:prio]

      setting.save!(validate: false)
    end
  end
end
