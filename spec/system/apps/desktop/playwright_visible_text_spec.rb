# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The text matchers and visible_text compare rendered text, unlike stock Playwright.
RSpec.describe 'Playwright support > Visible text', app: :desktop_view, authenticated_as: false, type: :playwright do
  let(:area) { page.get_by_test_id('area') }

  before do
    page.set_content(<<~HTML)
      <div data-testid="area">
        <p>First <span hidden>selectable</span> customer text</p>
        <p hidden>Only hidden</p>
        <button>Action <span hidden>secret</span></button>
      </div>
    HTML
  end

  describe 'text matchers' do
    it 'ignore hidden text by default' do
      expect(area).to contain_text('First customer text')
      expect(area).to not_contain_text('selectable')
      expect(area).to not_contain_text('Only hidden')
      expect(area).not_to contain_text('selectable')
    end

    it 'compare the whole text with have_text' do
      expect(page.locator('p').first).to have_text('First customer text')
      expect(page.locator('p').first).to not_have_text('First selectable customer text')
    end

    it 'count hidden text with useInnerText: false' do
      expect(area).to contain_text('First selectable customer text', useInnerText: false)
      expect(area).to contain_text('Only hidden', useInnerText: false)
      expect(page.locator('p').first).to have_text('First selectable customer text', useInnerText: false)
      expect(area).to not_contain_text('Nothing like it', useInnerText: false)
      expect(area).not_to contain_text('First customer text', useInnerText: false)
    end
  end

  describe 'visible_text' do
    it 'does not find a phrase that needs hidden text' do
      expect(area.filter(has: visible_text('First customer text'))).to have_count(1)
      expect(area.filter(has: visible_text('First selectable customer text'))).to have_count(0)
      expect(area.filter(has: visible_text('Only hidden'))).to have_count(0)
    end

    it 'finds the smallest element, ignoring the case unless exact' do
      page.set_content('<div id="outer"><span>Some Text</span></div>')

      expect(page.locator('#outer').filter(has: visible_text('some text'))).to have_count(1)
      expect(page.locator('#outer').filter(has: visible_text('some text', exact: true))).to have_count(0)
      expect(page.locator('div').filter(has: visible_text('Some Text', exact: true))).to have_count(1)
      expect(page.locator('body').locator('rendered-text={"text":"some text","exact":false}')).to have_count(1)
    end

    it 'finds the element itself and takes exact:' do
      expect(page.get_by_role('button').filter(has: visible_text('Action'))).to have_count(1)
      expect(page.get_by_role('button').filter(has: visible_text('Action', exact: true))).to have_count(1)
      expect(page.get_by_role('button').filter(has: visible_text('Act', exact: true))).to have_count(0)
    end
  end
end
