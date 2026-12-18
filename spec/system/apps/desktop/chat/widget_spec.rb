# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# An agent of the desktop view chats with the visitor of a website, on the new and on the old widget.
#   The widgets are found by their classes: the old one has no accessible names and stays as it is
#   for the websites that embed it, the new one keeps its markup.
RSpec.describe 'Desktop > Chat > Widget', app: :desktop_view, authenticated_as: :agent, performs_jobs: true, type: :playwright do
  let(:topic)    { Chat.first }
  let(:greeting) { 'Hello, how can I help you?' }
  let(:agent) do
    create(:agent, firstname: 'Anna', lastname: 'Agent', preferences: { chat: { active: { topic.id.to_s => 'on' }, phrase: { topic.id.to_s => greeting } } })
  end

  def chat_window
    main_content.get_by_role('region', name: %r{ #\d+$})
  end

  # Its greeting is sent by a job, after a delay. The window opens through a subscription, which
  #   can come before the accept has queued the job.
  def accept_chat
    main_content.get_by_role('button', name: 'Accept chat').click
    wait_for_mutation('chatSessionAccept')

    expect(chat_window.get_by_role('textbox', name: 'Message')).to be_visible

    perform_enqueued_jobs(only: ChatGreetingJob)
  end

  def send_agent_message(message)
    type_in_editor('Message', message, within: chat_window)
    chat_window.get_by_role('button', name: 'Send').click

    expect(chat_window).to contain_text(message)
  end

  def open_widget
    page.locator('.zammad-chat .js-chat-open').click

    expect(page.locator('.zammad-chat.zammad-chat-is-open')).to be_visible
  end

  def close_widget
    page.locator('.zammad-chat .js-chat-toggle .zammad-chat-header-icon').click
  end

  def send_visitor_message(message)
    page.locator('.zammad-chat-input').fill(message)
    page.locator('.zammad-chat-input').press('Enter')

    expect(page.locator('.zammad-chat-message--customer', hasText: message)).to have_count(1)
  end

  def agent_messages
    page.locator('.zammad-chat-message--agent')
  end

  shared_examples 'chatting with an agent of the desktop view' do
    before do
      Setting.set('chat', true)
      create(:'chat/agent', updated_by: agent, created_by: agent)

      open_desktop('/chat')

      # A waiting visitor is only announced to an agent who already listens.
      wait_for_subscription_start('chatAgentStateUpdates')
    end

    it 'greets the visitor after the accept, exchanges messages and ends when the visitor closes the chat' do
      agent_page = page

      in_own_browser(name: 'visitor') do
        visit_website
        open_widget

        on_tab(agent_page) do
          expect(main_content).to contain_text('There are waiting customers')
        end

        # A greeting queued before the accept is used up here, and none comes after it.
        perform_enqueued_jobs(only: ChatGreetingJob)

        expect(agent_messages).to have_count(0)

        on_tab(agent_page) { accept_chat }

        expect(agent_messages).to have_text([greeting])

        send_visitor_message('My printer is offline.')

        on_tab(agent_page) do
          expect(chat_window).to contain_text('My printer is offline.')

          send_agent_message('Switch it off and on again.')
        end

        expect(agent_messages.last).to have_text('Switch it off and on again.')

        close_widget

        on_tab(agent_page) do
          expect(chat_window).to contain_text('closed the conversation.')
        end
      end
    end

    it 'ends the chat for the visitor when the agent ends it' do
      agent_page = page

      in_own_browser(name: 'visitor') do
        visit_website
        open_widget

        on_tab(agent_page) do
          accept_chat

          chat_window.get_by_role('button', name: 'Disconnect').click
          page.get_by_role('dialog').get_by_role('button', name: 'End conversation').click
        end

        expect(page.locator('.zammad-chat-status')).to contain_text('Chat von Anna Agent geschlossen')
      end
    end
  end

  context 'with the new widget' do
    it_behaves_like 'chatting with an agent of the desktop view' do
      def visit_website
        raise 'The chat widget is not built, run `pnpm build:chat-widget` first.' if !ChatWidgetController::MANIFEST.exist?

        page.goto('/assets/chat/znuny-widget.html')
      end
    end
  end

  context 'with the old widget', websocket: true do
    it_behaves_like 'chatting with an agent of the desktop view' do
      # The test page gives up waiting for an agent after six seconds.
      def visit_website
        page.goto("/assets/chat/znuny-no-jquery.html?port=#{WS_PORT}")
        page.wait_for_function('() => window.chat?.waitingListTimeout')
        page.evaluate('() => { chat.options.waitingListTimeout = 10; chat.waitingListTimeout.options.timeout = 10 }')
      end
    end
  end
end
