# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module PlaywrightNative
  module FormHelpers
    # The form field with this label, i.e. its FormKit outer element. Views kept alive in the
    #   background, like other taskbar tabs, keep their hidden fields.
    def field(label, within: page)
      within.locator('.formkit-outer', has: page.locator('label').get_by_text(label, exact: true)).filter(visible: true)
    end

    # The selected options of a select, autocomplete or tree select, or the entries of a selection
    #   list, which lists them outside of its add field.
    def selected_options(label, within: page)
      outer = field(label, within:)
      return outer.get_by_role('list', name: label).get_by_role('listitem') if selection_list?(outer)

      outer.get_by_role('combobox').get_by_role('listitem')
    end

    def fill_field(label, value, within: page)
      outer = field(label, within:)

      after_form_update_of(outer) { outer.get_by_label(label, exact: true).fill(value) }
    end

    # The rich text editor of the field, a textbox named like it.
    def editor(label, within: page)
      field(label, within:).get_by_role('textbox', name: label)
    end

    # Types like a user: a string as text, a symbol presses the key of that name. A click focuses
    #   the editor only if it has no focus yet, so a cursor placed before stays where it is.
    def type_in_editor(label, *keys, within: page)
      outer   = field(label, within:)
      textbox = editor(label, within:)

      wait_for_editor_ready(textbox)
      textbox.click if !textbox.evaluate('(textbox) => textbox.contains(document.activeElement)')

      after_form_update_of(outer) do
        keys.each { |key| key.is_a?(Symbol) ? page.keyboard.press(key.to_s.camelize) : page.keyboard.type(key) }
      end
    end

    # Types the mention and picks the user from the suggestions, which subscribes them.
    def mention_in_editor(label, user, within: page)
      type_in_editor(label, "@@#{user.firstname}", within:)

      after_form_update_of(field(label, within:)) do
        page.get_by_role('listbox', name: 'Users').get_by_role('option', name: user.fullname).click
      end
    end

    def select_option(label, option, within: page)
      choose_from_menu(label, within:) do |_combobox, menu|
        menu.get_by_role('option', name: option).click
      end
    end

    # For autocompletes and tree selects. With a block, the block picks from the menu.
    def search_for_option(label, query, option: query, within: page)
      choose_from_menu(label, within:) do |combobox, menu|
        combobox.get_by_role('searchbox').fill(query)
        next yield menu if block_given?

        menu.get_by_role('option', name: option).click
      end
    end

    # A field marked data-triggers-form-updater asks the server again after a change, and the
    #   form renders the answer anew. A field teleported out of its form, like the ticket
    #   attributes in the sidebar, has no form around it, so any form of the page may answer.
    def after_form_update_of(field, &)
      return yield if field.get_attribute('data-triggers-form-updater') != 'true'

      forms = field.evaluate('outer => outer.closest("form") ? [outer.closest("form").id] : [...document.forms].map((form) => form.id)')

      await_form_updater(*forms, &)
    end

    # The form is aria-busy while its form updater request is open and sets a test flag once it
    #   has applied the answer. One answer can lead to the next request, so the change waits for
    #   quiet forms before and after.
    def await_form_updater(*forms)
      flags = forms.map { |form| "#{form}.formUpdater.applied" }

      wait_for_quiet_forms
      page.evaluate('(flags) => flags.forEach((flag) => window.testFlags.clear(flag))', arg: flags)

      yield

      begin
        page.wait_for_function('(flags) => flags.some((flag) => window.testFlags.get(flag))', arg: flags)
      rescue Playwright::TimeoutError
        raise "Form updater answer not applied to #{forms.join(', ')}"
      end
      wait_for_quiet_forms
    end

    private

    def selection_list?(outer)
      outer.get_attribute('data-type') == 'selectionList'
    end

    # Checked every frame, Playwright's expectations would wait up to a second between checks.
    def wait_for_quiet_forms
      page.wait_for_function('() => !document.querySelector("form[aria-busy]")')
    end

    # A menu that opens upwards grows from its bottom edge, a click on a moving option goes astray.
    def wait_for_menu_to_open(menu)
      page.wait_for_function(<<~JS, arg: menu.element_handle)
        (menu) => !document.getAnimations().some(({ effect, playState }) =>
          playState === 'running' && effect?.target && (effect.target.contains(menu) || menu.contains(effect.target)))
      JS
    end

    # The menu is teleported to the end of the document; the field's combobox names it in aria-controls.
    def choose_from_menu(label, within:)
      outer    = field(label, within:)
      combobox = outer.get_by_role('combobox')

      after_form_update_of(outer) do
        combobox.click

        menu = page.locator("##{combobox.get_attribute('aria-controls')}").get_by_role('menu')
        expect(menu).to be_visible
        wait_for_menu_to_open(menu)
        multiple = menu.get_by_role('listbox').get_attribute('aria-multiselectable') == 'true'

        yield combobox, menu

        # A single choice closes the menu. Escape while it closes would close a flyout around it.
        page.keyboard.press('Escape') if multiple
        expect(menu).to have_count(0)
      end
    end
  end

  # Built on `field` and `after_form_update_of` of the form helpers. The date format and the
  #   picker's labels follow the user's locale, the helpers know only en-US.
  module DateFieldHelpers
    # The typed input of a date or a date and time field, its value is MM/DD/YYYY or
    #   MM/DD/YYYY hh:mm am.
    def date_input(label, within: page)
      field(label, within:).get_by_role('spinbutton')
    end

    # Picks the date in the date picker. The picker is teleported to the end of the document.
    def pick_date(label, date, within: page)
      ensure_en_us_locale
      outer = field(label, within:)

      after_form_update_of(outer) do
        picker = open_date_picker(outer)
        pick_day(picker, date)

        expect(picker).to have_count(0)
      end
    end

    # Picks the day in the date picker, which then shows the time.
    def pick_date_time(label, time, within: page)
      ensure_en_us_locale
      outer = field(label, within:)

      after_form_update_of(outer) do
        picker = open_date_picker(outer)
        pick_day(picker, time)

        # A complete value is applied as it is typed.
        picker.get_by_role('spinbutton', name: 'Hours').press_sequentially(time.strftime('%I'))
        picker.get_by_role('spinbutton', name: 'Minutes').press_sequentially(time.strftime('%M'))

        meridiem = picker.get_by_role('button', name: 'Toggle AM/PM mode')
        meridiem.click if !meridiem.inner_text.casecmp?(time.strftime('%p'))
        expect(meridiem).to have_text(time.strftime('%p'), ignoreCase: true)

        picker.get_by_role('button', name: 'Done', exact: true).click
        expect(picker).to have_count(0)
      end
    end

    # Types the date with keys only, a click would open the picker. Tab leaves the field and
    #   settles the entry.
    def type_date(label, date, within: page)
      ensure_en_us_locale
      outer = field(label, within:)
      input = date_input(label, within:)

      after_form_update_of(outer) do
        input.press('Home')
        input.press_sequentially(date.strftime('%m%d%Y'))
        input.press('Tab')
      end
    end

    # Types the date and the time with keys only, like type_date.
    def type_date_time(label, time, within: page)
      ensure_en_us_locale
      outer = field(label, within:)
      input = date_input(label, within:)

      after_form_update_of(outer) do
        input.press('Home')
        input.press_sequentially(time.strftime('%m%d%Y%I%M%p'))
        input.press('Tab')
      end
    end

    private

    def open_date_picker(outer)
      outer.get_by_role('button', name: %r{^(Choose|Change) date}).click

      page.get_by_role('dialog', name: 'Choose date')
    end

    # The walk goes up to the year view and back down, so any date takes a known number of clicks.
    def pick_day(picker, date)
      picker.get_by_role('button', name: 'Open the months overlay').click
      picker.get_by_role('button', name: 'Open the years overlay').click

      years   = picker.get_by_role('grid', name: 'The year picker')
      decades = (date.year / 10) - (years.get_by_role('button').first.inner_text.to_i / 10)
      decades.abs.times { picker.get_by_role('button', name: "#{decades.positive? ? 'Next' : 'Previous'} decade").click }

      years.get_by_role('button', name: date.year.to_s, exact: true).click
      picker.get_by_role('button', name: date.strftime('%B %Y'), exact: true).click
      picker.get_by_role('button', name: "#{date.strftime('%A, %B')} #{date.day.ordinalize}, #{date.year}", exact: true).click
    end

    def ensure_en_us_locale
      locale = page.locator('html').get_attribute('lang')
      return if locale == 'en-us'

      raise "The date helpers know only the en-US locale, the page uses #{locale}."
    end
  end
end

RSpec.configure do |config|
  config.include PlaywrightNative::FormHelpers, type: :playwright
  config.include PlaywrightNative::DateFieldHelpers, type: :playwright
end
