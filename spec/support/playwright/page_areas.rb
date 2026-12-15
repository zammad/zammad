# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module PlaywrightNative
  module PageAreas
    def page_navigation
      page.get_by_role('navigation', name: 'Navigation')
    end

    def main_content
      page.get_by_role('main')
    end

    def main_sidebar
      page.get_by_role('complementary', name: 'Main sidebar')
    end

    def content_sidebar
      page.get_by_role('complementary', name: 'Content sidebar')
    end

    # The header on top of the content. A ticket and the knowledge base keep a second one for the
    #   scrolled state. In a ticket the one not in use only turns inert, which role locators do
    #   not skip. Article headers come after it.
    def content_header
      main_content.locator('header:not([inert])').first
    end

    # A collapsed sidebar shows them in a popover outside of it.
    def taskbar_tabs
      page.get_by_role('tree', name: 'User taskbar tabs', exact: true).get_by_role('treeitem')
    end

    def taskbar_tab(title)
      taskbar_tabs.filter(has: visible_text(title, exact: true))
    end

    def related_tickets
      content_sidebar.get_by_role('group', name: 'Related tickets')
    end

    # The button of the user menu is named after the user.
    def user_menu(user)
      page.get_by_role('button', name: user.fullname, exact: true)
    end

    def notifications_button
      page.get_by_role('button', name: 'Notifications', exact: true)
    end

    def flyout(title)
      page.get_by_role('complementary', name: title, exact: true)
    end

    # For filter(has:), as hasText and get_by_text also match hidden text, even inside a rendered
    #   element. Finds the smallest rendered element whose rendered text holds the text.
    def visible_text(text, exact: false)
      page.locator("rendered-text=#{{ text:, exact: }.to_json}").filter(visible: true)
    end

    # Notifications share the alert role with the app's other alerts.
    def notification(text)
      page.get_by_role('alert').filter(has: visible_text(text))
    end

    # The ticket's floating toolbar offers an icon-only copy while the articles are not scrolled
    #   to the end, the article list's button carries the text.
    def add_internal_note_button
      main_content.get_by_role('button', name: 'Add internal note', exact: true).filter(has: visible_text('Add internal note'))
    end

    # An article of a ticket with its actions. Its body is an article of its own inside.
    def ticket_article(text)
      main_content.get_by_role('article').filter(has: visible_text(text)).filter(has: page.get_by_role('button', name: 'Action menu button'))
    end

    # The body rows of a table, without its header row.
    def table_rows(caption, within: page)
      within.get_by_role('table', name: caption).get_by_role('row').filter(has: page.get_by_role('cell'))
    end
  end
end

RSpec.configure do |config|
  config.include PlaywrightNative::PageAreas, type: :playwright
end
