# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

RSpec.shared_examples 'routing settings page tabs' do |page_name, tabs|
  let(:first_tab)  { tabs[0] }
  let(:second_tab) { tabs[1] }
  let(:third_tab)  { tabs[2] }

  def expect_active_tab(target)
    within :active_content do
      expect(page).to have_css(".nav-tabs li.active a[href='##{target}']")
      expect(page).to have_css(".tab-pane.active##{target}")
    end
  end

  def click_tab(target)
    within :active_content do
      click(:href, "##{target}")
    end
  end

  it 'opens the tab given in the URL' do
    visit "settings/#{page_name}/#{second_tab}"
    expect_active_tab(second_tab)

    visit "settings/#{page_name}/#{third_tab}"
    expect_active_tab(third_tab)
  end

  it 'puts the selected tab into the URL and steps back through the tabs' do
    visit "settings/#{page_name}"
    expect_active_tab(first_tab)
    expect_current_route("settings/#{page_name}/#{first_tab}")

    click_tab(second_tab)
    expect_current_route("settings/#{page_name}/#{second_tab}")

    click_tab(third_tab)
    expect_current_route("settings/#{page_name}/#{third_tab}")

    page.go_back
    expect_current_route("settings/#{page_name}/#{second_tab}")
    expect_active_tab(second_tab)

    page.go_back
    expect_current_route("settings/#{page_name}/#{first_tab}")
    expect_active_tab(first_tab)
  end

  it 'prefers the tab in the URL over the remembered tab' do
    visit "settings/#{page_name}"
    click_tab(second_tab)
    expect_active_tab(second_tab)

    visit 'settings/branding'
    within(:active_content) { expect(page).to have_css('h1', text: 'Branding') }

    visit "settings/#{page_name}/#{third_tab}"
    expect_active_tab(third_tab)
  end

  it 'keeps the tab in the URL when the interface is rendered anew' do
    visit "settings/#{page_name}"
    click_tab(second_tab)
    expect_active_tab(second_tab)

    visit "settings/#{page_name}/#{third_tab}"
    expect_active_tab(third_tab)

    page.execute_script("App.Event.trigger('ui:rerender')")
    expect_active_tab(third_tab)
    expect_current_route("settings/#{page_name}/#{third_tab}")
  end

  it 'keeps the tab of a URL without a tab when the interface is rendered anew' do
    visit "settings/#{page_name}"
    click_tab(second_tab)
    expect_active_tab(second_tab)

    visit "settings/#{page_name}/#{third_tab}"
    expect_active_tab(third_tab)

    visit "settings/#{page_name}"
    expect_current_route("settings/#{page_name}/#{third_tab}")

    page.execute_script("App.Event.trigger('ui:rerender')")
    expect_active_tab(third_tab)
    expect_current_route("settings/#{page_name}/#{third_tab}")
  end
end
