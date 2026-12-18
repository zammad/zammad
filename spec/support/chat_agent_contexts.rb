# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# What an agent does in the chat of the old interface, for system specs of both chat widgets.
RSpec.shared_context 'with an agent of the old interface in the chat' do
  let(:agent_chat_switch_selector)    { '#navigation .js-chatMenuItem .js-switch' }
  let(:agent_chat_switch_on_selector) { "#{agent_chat_switch_selector} input:checked" }

  def authenticate
    Setting.set('chat', true)
    true
  end

  # Chat.coffee's switch() decides whether to auto-activate the (single, seeded)
  #   chat topic or show a "select at least one chat topic" modal based on
  #   App.Chat.count() - if that collection hasn't finished its async load yet
  #   right after a page visit, count() is transiently 0 and the wrong modal
  #   appears, blocking whatever click follows.
  def wait_for_chat_topics_loaded
    wait.until { page.evaluate_script('App.Chat.count()').positive? }
  end

  def enable_agent_chat
    switch_agent_chat_on
    click 'a[href="#customer_chat"]'
  end

  # The navigation menu is rendered anew while the app starts, e.g. when the chat
  #   status arrives. A click whose switch is replaced between mouse down and up
  #   gets lost, so it is repeated until the switch is on.
  def switch_agent_chat_on
    wait_for_chat_topics_loaded

    wait.until do
      click agent_chat_switch_selector if page.has_no_css?(agent_chat_switch_on_selector, visible: :all, wait: 0)
      page.has_css?(agent_chat_switch_on_selector, visible: :all, wait: 2)
    end

    wait_for_agent_chat_active
  end

  # The widget asks for the agent availability right on load and removes itself
  #   when the switch has not reached the server yet.
  def wait_for_agent_chat_active
    wait.until { Chat.active_agent_count(Chat.pluck(:id)).positive? }
  end

  # The accept button is always present in the DOM, but Chat.coffee only marks
  #   it with .is-active once the agent has been notified of the waiting
  #   customer.
  def accept_chat
    click '.active .js-acceptChat.is-active'
  end

  def send_agent_message(message)
    find('.active .chat-window .js-customerChatInput').send_keys(message)

    # Wait until the message is verifiably present in the input before clicking
    #   send, because ChatWindow#sendMessage silently sends nothing when the
    #   input is empty at the time of the click.
    #   send_keys sometimes fails to type into the contenteditable input at all
    #   (observed on Firefox headless, but not provably limited to it) - that is
    #   a failure of the test tooling, not product behavior, so set the text
    #   directly in that case regardless of the driver.
    wait.until do
      input = find('.active .chat-window .js-customerChatInput')
      input.execute_script('this.textContent = arguments[0]', message) if input.text != message
      input.text == message
    end

    # The send is deliberately clicked only once: a message that gets lost
    #   although it was present in the input is a product bug that has to
    #   surface here instead of being papered over by retyping and resending.
    expect(page).to have_no_css('.active .chat-window.is-offline')
    click '.active .chat-window .js-send'
    expect(page).to have_css('.active .chat-window .chat-message--agent', text: message)
  end
end
