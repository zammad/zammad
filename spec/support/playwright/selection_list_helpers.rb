# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module PlaywrightNative
  module SelectionListHelpers
    # Adds an entry to a selection list through its add field, named like the button that opens it.
    #   With a query, the add field searches for it first; a block can check the menu before the pick.
    #   The pick joins the list once the menu closes.
    def add_to_selection_list(label, option, add:, query: nil, within: page)
      outer = field(label, within:)

      after_form_update_of(outer) do
        outer.get_by_role('button', name: add, exact: true).click

        combobox = outer.get_by_role('combobox', name: add, exact: true)
        menu     = page.locator("##{combobox.get_attribute('aria-controls')}").get_by_role('menu')
        expect(menu).to be_visible
        wait_for_menu_to_open(menu)

        combobox.get_by_role('searchbox').fill(query) if query
        yield menu if block_given?
        menu.get_by_role('option', name: option).click
        menu.get_by_role('button', name: 'accept selection').click
        expect(menu).to have_count(0)
      end
    end

    def remove_from_selection_list(label, entry, remove:, within: page)
      outer = field(label, within:)

      after_form_update_of(outer) do
        selected_options(label, within:).filter(hasText: entry).get_by_role('button', name: remove, exact: true).click
      end
    end
  end
end

RSpec.configure do |config|
  config.include PlaywrightNative::SelectionListHelpers, type: :playwright
end
