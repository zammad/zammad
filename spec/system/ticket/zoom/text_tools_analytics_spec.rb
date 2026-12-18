# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Ticket Zoom > Text Tools Analytics', authenticated_as: :authenticate, type: :system do
  let(:group)            { Group.first }
  let(:agent)            { create(:agent, groups: [group]) }
  let(:ticket)           { create(:ticket, group:) }
  let(:ai_analytics_run) { create(:ai_analytics_run) }
  let(:reply_body)       { Faker::Lorem.unique.paragraph }

  let(:ai_service_text_tool_result) do
    Struct.new(:content, :stored_result, :ai_analytics_run, :fresh).new(
      content:          Faker::Lorem.unique.paragraph,
      stored_result:    nil,
      ai_analytics_run:,
      fresh:            false,
    )
  end

  def authenticate
    skip('Bubble menu does not work when using Chrome.') if %i[zammad_chromium zammad_chromium_mobile].include?(Capybara.current_driver)

    allow(AI::Provider::ZammadAI).to receive(:ping!).and_return(true)

    setup_ai_provider
    Setting.set('ai_assistance_text_tools', true)
    Setting.set('ui_richtext_bubble_menu', true)

    AI::TextTool.destroy_all
    create(:ai_text_tool, name: 'Dummy', instruction: 'Make it nice.')

    allow(Service::AIAssistance::TextTools).to receive(:execute).and_return(ai_service_text_tool_result)

    agent
  end

  before do |example|
    visit "ticket/zoom/#{ticket.id}"

    find(:richtext).send_keys(reply_body)

    # Wait for the taskbar update to finish.
    taskbar_timestamp = Taskbar.last.updated_at
    wait.until { Taskbar.last.updated_at != taskbar_timestamp }

    find(:richtext).send_keys([magic_key, 'a'])

    trigger_text_tools_modal if !example.metadata[:do_not_trigger_text_tools_modal]
  end

  def trigger_text_tools_modal
    find("[aria-label='AI Writing Assistant Tools']").click
    find('.js-action', text: 'Dummy').click

    modal_ready
  end

  it 'records usage implicitly', do_not_trigger_text_tools_modal: true do
    expect(ai_analytics_run.usages.find_by(user: agent)).to be_nil

    trigger_text_tools_modal

    expect(ai_analytics_run.usages.find_by(user: agent)).to have_attributes(
      rating: nil,
    )
  end

  it 'records positive feedback when giving thumbs up' do
    in_modal do
      click '.js-aiPositiveReaction'

      expect(page).to have_no_text('Any feedback on this result?')
        .and have_text('Thank you for your feedback.')
        .and have_no_css('.js-aiFeedbackButtons')
        .and have_css('.js-aiRegenerate')
        .and have_no_css('.js-aiCommentField')
    end

    expect(ai_analytics_run.usages.find_by(user: agent)).to have_attributes(
      rating: true,
    )
  end

  it 'records negative feedback when giving thumbs down (w/ optional comment)' do
    in_modal do
      expect(page).to have_text('Any feedback on this result?')
        .and have_no_text('Thank you for your feedback.')

      click '.js-aiNegativeReaction'

      expect(page).to have_no_text('Any feedback on this result?')
        .and have_field('comment', placeholder: 'Thanks for the feedback. Please explain what went wrong?')
        .and have_no_css('.js-aiFeedbackToolbar')
    end

    expect(ai_analytics_run.usages.find_by(user: agent)).to have_attributes(
      rating: false,
    )

    in_modal do
      fill_in 'comment', with: 'bad bot'
      click_on 'Submit Comment'

      expect(page).to have_text('Thank you for your feedback.')
        .and have_no_css('.js-aiCommentField')
        .and have_css('.js-aiRegenerate')
    end

    expect(ai_analytics_run.usages.find_by(user: agent)).to have_attributes(
      rating:  false,
      comment: 'bad bot',
    )
  end

  it 'records approval when accepting the result' do
    in_modal do
      click_on 'Approve'
    end

    expect(ai_analytics_run.usages.find_by(user: agent)).to have_attributes(
      context: {
        'approved' => true,
      },
    )
  end

  context 'when the modal is dismissed', do_not_trigger_text_tools_modal: true do
    let(:result_gate) { Queue.new }

    # As with a real request, the result only arrives once the modal is shown.
    before do
      allow(Service::AIAssistance::TextTools).to receive(:execute) do
        result_gate.pop(timeout: 30)
        ai_service_text_tool_result
      end

      trigger_text_tools_modal
      result_gate.push(true)
    end

    it 'closes after the result was only read' do
      in_modal do
        expect(page).to have_text('Any feedback on this result?')

        send_keys :escape
      end

      expect(page).to have_no_css('.modal')
    end

    it 'asks before a comment being written gets lost' do
      in_modal disappears: false do
        click '.js-aiNegativeReaction'
        fill_in 'comment', with: 'bad bot'

        dismiss_confirm 'The form content has been changed. Do you want to close it and lose your changes?' do
          send_keys :escape
        end

        expect(page).to have_field('comment', with: 'bad bot')
      end
    end

    it 'closes after the comment was submitted' do
      in_modal do
        click '.js-aiNegativeReaction'
        fill_in 'comment', with: 'bad bot'
        click_on 'Submit Comment'

        expect(page).to have_text('Thank you for your feedback.')

        send_keys :escape
      end

      expect(page).to have_no_css('.modal')
    end

    it 'closes after regenerating the result failed' do
      in_modal do
        expect(page).to have_text('Any feedback on this result?')

        allow(Service::AIAssistance::TextTools).to receive(:execute).and_raise(StandardError, 'Service unavailable')
        click '.js-aiRegenerate'

        expect(page).to have_text('Writing assistant could not generate text.')

        send_keys :escape
      end

      expect(page).to have_no_css('.modal')
    end
  end
end
