# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# What the browser and the database have to answer for, and nothing else. The state machine behind
#   the bar — which list is armed, what a picked mode previews, which mutation a Save sends — is
#   covered case by case in
#   app/frontend/apps/desktop/pages/knowledge-base/__tests__/knowledge-base-sorting.spec.ts, and the
#   order each mode produces in spec/models/knowledge_base/{category,answer}_spec.rb and the reorder
#   service specs.
#
# Left to this file: that a saved mode really comes back after a reload, that the automatic orders
#   are the ones the database collation and the editorial timestamps produce, and the pointer drag —
#   which needs client rectangles JSDOM does not have.
RSpec.describe 'Desktop > Knowledge Base > Sorting', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:agent)       { create(:agent, roles: [Role.find_by(name: 'Agent'), role_editor]) }
  let(:role_editor) { create(:role, permission_names: %w[knowledge_base.editor]) }

  let!(:knowledge_base) { create(:knowledge_base) }
  let(:primary_locale)  { knowledge_base.kb_locales.first }
  let(:locale)          { primary_locale.system_locale.locale }

  # Both modes stated rather than left to the defaults, and written after the create: a top level
  #   category has no answer mode above it to inherit, so its answers start on
  #   KnowledgeBase::DEFAULT_SORTING_MODE — and assigning the column default on create is invisible
  #   to dirty tracking, which is exactly when KnowledgeBase::Category#inherit_sorting_modes takes
  #   over. Every example below then starts from a hand-made order and says for itself when it
  #   wants another mode.
  let!(:category) do
    create(:knowledge_base_category,
           knowledge_base: knowledge_base,
           translations:   [build(:knowledge_base_category_translation, title: 'Arranged category', kb_locale: primary_locale)])
      .tap { |record| record.update!(category_sorting_mode: 'manual', answer_sorting_mode: 'manual') }
  end

  # Titles deliberately at odds with the positions the records are created in: an assertion that
  #   holds under either order proves nothing.
  let!(:zulu_subcategory) do
    create(:knowledge_base_category,
           knowledge_base: knowledge_base,
           parent:         category,
           translations:   [build(:knowledge_base_category_translation, title: 'Zulu subcategory', kb_locale: primary_locale)])
  end

  let!(:alpha_subcategory) do
    create(:knowledge_base_category,
           knowledge_base: knowledge_base,
           parent:         category,
           translations:   [build(:knowledge_base_category_translation, title: 'Alpha subcategory', kb_locale: primary_locale)])
  end

  let!(:zulu_answer) do
    create(:knowledge_base_answer, :published, category: category, translation_attributes: { title: 'Zulu answer' })
  end

  let!(:alpha_answer) do
    create(:knowledge_base_answer, :published, category: category, translation_attributes: { title: 'Alpha answer' })
  end

  let(:category_path) { "/knowledge-base/locale/#{locale}/category/#{category.id}" }

  # The lists take on another name while they are the one being arranged (see
  #   KnowledgeBaseBrowse.vue), which is also what a screen reader is given on entering them.
  def content_list(scope)
    main_content.get_by_role('list', name: { categories: 'Categories', answers: 'Answers' }.fetch(scope), exact: true)
  end

  def order_list(scope)
    main_content.get_by_role('list', name: { categories: 'Category order list', answers: 'Answer order list' }.fetch(scope), exact: true)
  end

  def card_titles(list)
    list.get_by_role('listitem').get_by_role('heading', level: 3)
  end

  def card(list, title)
    list.get_by_role('listitem').filter(has: page.get_by_role('heading', name: title, exact: true))
  end

  # An array checks the count and the order.
  def expect_listed(scope, titles)
    expect(card_titles(content_list(scope))).to have_text(titles)
  end

  def expect_arranged(scope, titles)
    expect(card_titles(order_list(scope))).to have_text(titles)
  end

  # The entry lives behind the header's action menu.
  def arm_sorting
    content_header.get_by_role('button', name: 'Additional actions').click
    page.get_by_role('menuitem', name: 'Sort content').click

    expect(page.get_by_role('tablist', name: 'Sorting mode')).to be_visible
  end

  def sorting_mode(name)
    page.get_by_role('tablist', name: 'Sorting mode').get_by_role('tab', name:, exact: true)
  end

  def show_answers
    page.get_by_role('tablist', name: 'Content type').get_by_role('tab', name: 'Answers').click
  end

  def save_sorting
    page.get_by_role('button', name: 'Save', exact: true).click
  end

  # Which item the keyboard is on, which the list says rather than the item: the focus stays on the
  #   list element itself, so `aria-activedescendant` naming the item's own DOM id is the only sign
  #   of it (see useKeyboardKeysForDragAndDrop.ts). An arrow key is handled a render later than the
  #   press, hence the waiting matcher.
  def expect_keyboard_on(scope, title)
    expect(order_list(scope)).to have_attribute('aria-activedescendant', card(order_list(scope), title).get_attribute('id'))
  end

  # What a press did is announced in the app's live region, which the list names as its
  #   description: what a screen reader reads out on the list.
  def expect_announced(scope, message)
    expect(order_list(scope)).to have_accessible_description(message)
  end

  describe 'picking a mode' do
    # One mode per list, so the two are set in one visit and have to come back independently of each
    #   other. The reopened bar is what reads them back: it starts every list on the mode the browsed
    #   node is stored with.
    it 'stores a mode for each list and reopens on it', :aggregate_failures do
      open_desktop(category_path)

      arm_sorting

      sorting_mode('Sort alphabetically').click

      show_answers
      sorting_mode('Sort by latest updates').click

      save_sorting

      wait_for_mutation('knowledgeBaseReorderCategories')
      wait_for_mutation('knowledgeBaseReorderAnswers')

      expect(category.reload).to have_attributes(
        category_sorting_mode: 'alphabetical',
        answer_sorting_mode:   'last_update',
      )

      reload_page

      expect_listed(:categories, ['Alpha subcategory', 'Zulu subcategory'])

      arm_sorting

      expect(sorting_mode('Sort alphabetically')).to have_attribute('aria-selected', 'true')

      show_answers

      expect(sorting_mode('Sort by latest updates')).to have_attribute('aria-selected', 'true')
    end

    # Everything below the bar leads away from a mode or an order that is not saved yet, so while it
    #   is up the cards are no links at all.
    it 'cannot open a category or an answer while the bar is up' do
      open_desktop(category_path)

      expect(card(content_list(:categories), 'Alpha subcategory').get_by_role('link')).to have_attribute('href', %r{/category/#{alpha_subcategory.id}$})
      expect(card(content_list(:answers), 'Alpha answer').get_by_role('link')).to have_attribute('href', %r{/answer/#{alpha_answer.id}$})

      arm_sorting

      expect(card(order_list(:categories), 'Alpha subcategory')).to be_visible
      expect(order_list(:categories).get_by_role('link')).to have_count(0)

      show_answers

      expect(card(order_list(:answers), 'Alpha answer')).to be_visible
      expect(order_list(:answers).get_by_role('link')).to have_count(0)
    end
  end

  describe 'the automatic modes' do
    # Deliberately not compared in Ruby: it orders by codepoint, PostgreSQL by the database
    #   collation, and the listing is the database's — see KnowledgeBase::Category.sorted_by_mode.
    #   What is asserted here is the locale the titles are taken from, which is the browsed one, with
    #   the same fallback chain the displayed title uses.
    context 'with a second locale' do
      let!(:alternative_locale) do
        create(:knowledge_base_locale, knowledge_base: knowledge_base, system_locale: Locale.find_by(locale: 'lt'))
      end

      before do
        # Reverses the alphabetical order against the primary locale: last there, first here.
        create(:knowledge_base_category_translation, category: zulu_subcategory, kb_locale: alternative_locale, title: 'Aardvark subcategory')

        category.update!(category_sorting_mode: 'alphabetical')
      end

      it 'lists alphabetically by the title shown in the browsed locale' do
        open_desktop(category_path)

        expect_listed(:categories, ['Alpha subcategory', 'Zulu subcategory'])
      end

      # The other subcategory has no translation in this locale, so it is both listed and sorted
      #   under the title it falls back to.
      it 'sorts an untranslated category by the title it falls back to' do
        open_desktop("/knowledge-base/locale/lt/category/#{category.id}")

        expect_listed(:categories, ['Aardvark subcategory', 'Alpha subcategory'])
      end
    end

    # `edited_at` of the answer's own translation, moved by an edit and by nothing else. Written
    #   here rather than driven through the answer editor, which has its own specs: what this
    #   asserts is the listing that reads the timestamp back.
    it 'lists the most recently edited answer first' do
      category.update!(answer_sorting_mode: 'last_update')

      open_desktop(category_path)

      expect_listed(:answers, ['Alpha answer', 'Zulu answer'])

      zulu_answer.translations.first.update!(title: 'Zulu answer, edited')

      reload_page

      expect_listed(:answers, ['Zulu answer, edited', 'Alpha answer'])
    end
  end

  describe 'arranging by hand' do
    # From the tile itself, which is the whole drag target: the grip the card shows while the bar is
    #   up is decorative (see KnowledgeBaseCategoryCard.vue).
    it 'persists a category dragged into a new place', :aggregate_failures do
      open_desktop(category_path)

      arm_sorting

      expect_arranged(:categories, ['Zulu subcategory', 'Alpha subcategory'])

      zulu = card(order_list(:categories), 'Zulu subcategory')

      expect(zulu).to have_attribute('draggable', 'true')

      zulu.drag_to(card(order_list(:categories), 'Alpha subcategory'))

      expect_arranged(:categories, ['Alpha subcategory', 'Zulu subcategory'])

      save_sorting

      wait_for_mutation('knowledgeBaseReorderCategories')

      expect(category.children.reorder(position: :asc).pluck(:id)).to eq([alpha_subcategory.id, zulu_subcategory.id])

      reload_page

      expect_listed(:categories, ['Alpha subcategory', 'Zulu subcategory'])
    end

    it 'persists an answer dragged into a new place', :aggregate_failures do
      open_desktop(category_path)

      arm_sorting
      show_answers

      expect_arranged(:answers, ['Zulu answer', 'Alpha answer'])

      zulu = card(order_list(:answers), 'Zulu answer')

      expect(zulu).to have_attribute('draggable', 'true')

      zulu.drag_to(card(order_list(:answers), 'Alpha answer'))

      expect_arranged(:answers, ['Alpha answer', 'Zulu answer'])

      save_sorting

      wait_for_mutation('knowledgeBaseReorderAnswers')

      expect(category.answers.reorder(position: :asc).pluck(:id)).to eq([alpha_answer.id, zulu_answer.id])

      reload_page

      expect_listed(:answers, ['Alpha answer', 'Zulu answer'])
    end

    # The keyboard path, end to end in a real browser: the grid itself is what takes the focus, so
    #   `aria-activedescendant` is the only thing that says which tile the arrow keys are on, and
    #   the live region is the only thing that says what a press did. Which order the presses stage
    #   is covered in the frontend spec above — asserted here is that a real browser's focus and
    #   live region carry them, and that Save writes the result down.
    #
    # Sideways, not down: the tiles are laid out as a grid, and two of them sit in one row — where
    #   down and up wrap within the column and land back on the tile they started from (see
    #   useKeyboardKeysForDragAndDrop).
    it 'persists an order made by keyboard, announcing what it did', :aggregate_failures do
      open_desktop(category_path)

      arm_sorting

      # Entering the grid is what starts the keyboard on the first tile, which this Space then holds
      #   for a swap. Nothing but the list itself takes the focus while the bar is up: the cards have
      #   lost their links.
      order_list(:categories).focus

      expect(order_list(:categories)).to be_focused

      page.keyboard.press('Space')

      expect_keyboard_on(:categories, 'Zulu subcategory')
      expect_announced(:categories, 'Zulu subcategory selected. Use arrow keys to choose drop position, then press Space.')

      page.keyboard.press('ArrowRight')

      # The arrow key moved the grid's own idea of where the keyboard is, so the next press acts on
      #   the tile it landed on.
      expect_keyboard_on(:categories, 'Alpha subcategory')

      page.keyboard.press('Space')

      expect_announced(:categories, 'Swapped Zulu subcategory with Alpha subcategory. Zulu subcategory moved to position 2.')

      expect_arranged(:categories, ['Alpha subcategory', 'Zulu subcategory'])

      save_sorting

      wait_for_mutation('knowledgeBaseReorderCategories')

      expect(category.children.reorder(position: :asc).pluck(:id)).to eq([alpha_subcategory.id, zulu_subcategory.id])

      reload_page

      expect_listed(:categories, ['Alpha subcategory', 'Zulu subcategory'])
    end

    # Where the next category and the next answer land, which is the one thing the manual mode
    #   cannot derive from the content itself. The records are created behind the page rather than
    #   through the add flyout and the answer editor, both of which have their own specs — what is
    #   asserted here is the position the listing then shows them in.
    it 'lists content created later at the bottom', :aggregate_failures do
      open_desktop(category_path)

      expect_listed(:categories, ['Zulu subcategory', 'Alpha subcategory'])

      create(:knowledge_base_category,
             knowledge_base: knowledge_base,
             parent:         category,
             translations:   [build(:knowledge_base_category_translation, title: 'Added subcategory', kb_locale: primary_locale)])

      create(:knowledge_base_answer, :published, category: category, translation_attributes: { title: 'Added answer' })

      reload_page

      expect_listed(:categories, ['Zulu subcategory', 'Alpha subcategory', 'Added subcategory'])
      expect_listed(:answers, ['Zulu answer', 'Alpha answer', 'Added answer'])
    end
  end

  # The root lists categories and holds no answers, and its mode lives on the knowledge base itself
  #   — so arranging the top level says nothing about how any category arranges its own content.
  describe 'the knowledge base root' do
    before do
      create(:knowledge_base_category,
             knowledge_base: knowledge_base,
             translations:   [build(:knowledge_base_category_translation, title: 'Another category', kb_locale: primary_locale)])
    end

    it 'sorts its top level independently of a category', :aggregate_failures do
      open_desktop("/knowledge-base/locale/#{locale}")

      arm_sorting

      # No answers here, so there is nothing to pick between.
      expect(page.get_by_role('tablist', name: 'Content type')).to have_count(0)

      sorting_mode('Sort alphabetically').click
      save_sorting

      wait_for_mutation('knowledgeBaseReorderRootCategories')

      expect(knowledge_base.reload.category_sorting_mode).to eq('alphabetical')
      expect(category.reload).to have_attributes(category_sorting_mode: 'manual', answer_sorting_mode: 'manual')

      expect_listed(:categories, ['Another category', 'Arranged category'])
    end
  end

  context 'without editor access' do
    let(:agent)       { create(:agent, roles: [Role.find_by(name: 'Agent'), role_reader]) }
    let(:role_reader) { create(:role, permission_names: %w[knowledge_base.reader]) }

    # A category a reader can see at all has to hold something published: an empty one is not
    #   listed for them, and this example wants both listings on screen.
    before do
      create(:knowledge_base_answer, :published, category: zulu_subcategory)
      create(:knowledge_base_answer, :published, category: alpha_subcategory)
    end

    # A reader has no action the header menu could hold, so there is no menu at all — and nothing
    #   the bar would be reachable through.
    it 'offers no sorting and nothing to drag', :aggregate_failures do
      open_desktop(category_path)

      expect(card(content_list(:categories), 'Zulu subcategory')).to be_visible
      expect(card(content_list(:answers), 'Zulu answer')).to be_visible

      expect(page.get_by_role('button', name: 'Additional actions')).to have_count(0)
      expect(main_content.locator('[draggable="true"]')).to have_count(0)
    end
  end
end
