# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The widget of the new stack on a page of a website, see public/assets/chat/znuny-widget.html. It
#   has to work without the websocket server, which only the old interface of the agent needs.
#   The old widget is covered by spec/system/chat_spec.rb.
RSpec.describe 'Chat widget for websites', authenticated_as: false, type: :system, websocket: false do
  let(:topic) { Chat.first }
  let(:agent) { create(:agent, preferences: { chat: { active: { topic.id.to_s => 'on' } } }) }

  def visit_website(**params)
    visit "/assets/chat/znuny-widget.html?#{params.to_query}"
  end

  before do
    # Its script is built on its own and not committed.
    raise 'The chat widget is not built, run `pnpm build:chat-widget` first.' if !ChatWidgetController::MANIFEST.exist?

    Setting.set('chat', true)
  end

  context 'with an agent who is available' do
    before { create(:'chat/agent', updated_by: agent, created_by: agent) }

    it 'shows the collapsed widget, in the look of the snippet and the language of the page', :aggregate_failures do
      visit_website

      expect(page).to have_css('.zammad-chat.zammad-chat--flat.zammad-chat-is-shown:not(.zammad-chat-is-open)')
      expect(page).to have_css('.zammad-chat-welcome-text', text: 'Chatte mit uns!')
      expect(page).to have_css('.zammad-chat-header[style*="background: #494d52"]')
      expect(page).to have_css('.open-zammad-chat:not(.is-inactive)')
    end

    it 'stays hidden until the button of the website opens it', :aggregate_failures do
      visit_website(show: false)

      expect(page).to have_css('.zammad-chat', visible: :all)
      expect(page).to have_no_css('.zammad-chat-is-shown', visible: :all)

      # The button only opens the widget once it knows that an agent is available.
      click '.open-zammad-chat:not(.is-inactive)'

      expect(page).to have_css('.zammad-chat.zammad-chat-is-shown.zammad-chat-is-open')
      expect(page).to have_css('.zammad-chat-modal-text', text: 'Verbinde')
    end

    it 'removes itself and hides the button when it is not opened for the idle time', :aggregate_failures do
      visit_website(idleTimeout: 0.1)

      expect(page).to have_css('.zammad-chat-is-shown')

      expect(page).to have_no_css('.zammad-chat', visible: :all, wait: 20)
      expect(page).to have_css('.open-zammad-chat.is-inactive[style*="display: none"]', visible: :all)
    end
  end

  context 'with an agent in the old interface', authenticated_as: :authenticate, websocket: true do
    include_context 'with an agent of the old interface in the chat'

    let(:agent_name)   { User.find_by(login: 'admin@example.com').fullname }
    let(:agent_phrase) { nil }

    def open_widget
      click '.zammad-chat .js-chat-open'

      expect(page).to have_css('.zammad-chat-is-open')
    end

    def close_widget
      click '.zammad-chat .js-chat-toggle .zammad-chat-header-icon'

      expect(page).to have_no_css('.zammad-chat-is-open')
    end

    def start_chat(**params)
      using_session :visitor do
        visit_website(**params)
        open_widget
      end

      accept_chat

      expect(page).to have_css('.active .chat-window .js-body')
    end

    def send_visitor_message(message)
      find('.zammad-chat .zammad-chat-input').send_keys(message, :enter)

      expect(page).to have_css('.zammad-chat-message--customer', text: message, count: 1)
    end

    before do
      # The old interface greets with a phrase of the user it loaded. Its switch replaces chat
      #   preferences without an active topic.
      if agent_phrase
        admin = User.find_by(login: 'admin@example.com')
        admin.preferences[:chat] = { active: { topic.id.to_s => 'on' }, phrase: { topic.id.to_s => agent_phrase } }
        admin.save!
      end

      visit '/'

      enable_agent_chat
    end

    it 'exchanges messages in each direction, starting on the side of the agent', :aggregate_failures do
      start_chat

      expect(page).to have_css('.active .chat-window .js-body', text: '/assets/chat/znuny-widget.html')

      send_agent_message('my name is me')

      using_session :visitor do
        expect(page).to have_css('.zammad-chat-agent-name', text: agent_name)
        expect(page).to have_css('.zammad-chat-agent-status[data-status=online]', text: 'Online')
        expect(page).to have_css('.zammad-chat-timestamp', text: 'Heute')
        expect(page).to have_css('.zammad-chat-message--agent', text: 'my name is me')

        send_visitor_message('my name is visitor')
      end

      expect(page).to have_css('.active .chat-window .chat-message--customer', text: 'my name is visitor')

      using_session(:visitor) { close_widget }

      expect(page).to have_css('.active .chat-window', text: 'closed the conversation')
    end

    it 'exchanges messages starting on the side of the visitor, until the agent closes the chat', :aggregate_failures do
      start_chat

      using_session :visitor do
        expect(page).to have_css('.zammad-chat-agent-status', text: 'Online')

        send_visitor_message('my name is visitor')
      end

      expect(page).to have_css('.active .chat-window .chat-message--customer', text: 'my name is visitor')

      send_agent_message('my name is me')

      using_session :visitor do
        expect(page).to have_css('.zammad-chat-message--agent', text: 'my name is me')
      end

      click '.active .chat-window .js-disconnect:not(.is-hidden)'
      click '.active .chat-window .js-close'

      using_session :visitor do
        expect(page).to have_css('.zammad-chat-status', text: "Chat von #{agent_name} geschlossen")
        expect(page).to have_css('.zammad-chat-agent-status[data-status=offline]', text: 'Offline')
        expect(page).to have_css('.zammad-chat-input[contenteditable=false]')

        close_widget
        open_widget
      end

      accept_chat

      expect(page).to have_css('.active .chat-window .js-body')
    end

    it 'shows the visitor that the agent types' do
      start_chat

      # A widget that missed the accept learns of the agent by the first keys and shows the sign
      #   from the next ones on. The old interface tells of them every 1.4 seconds at most.
      wait.until do
        find('.active .chat-window .js-customerChatInput').send_keys('my na')

        using_session(:visitor) { page.has_css?('.zammad-chat-message--typing', wait: 2) }
      end
    end

    it 'goes on with the chat after the page was loaded anew, and tells the agent where the visitor is', :aggregate_failures do
      start_chat

      send_agent_message('before the reload')

      using_session :visitor do
        expect(page).to have_css('.zammad-chat-message--agent', text: 'before the reload')

        send_visitor_message('also before')
      end

      # The widget shows its message at once. Loaded anew before the server has it, it would be lost.
      expect(page).to have_css('.active .chat-window .chat-message--customer', text: 'also before')

      using_session :visitor do
        find('.zammad-chat .zammad-chat-input').send_keys('not sent yet')

        refresh

        expect(page).to have_css('.zammad-chat.zammad-chat-is-open')
        expect(page).to have_css('.zammad-chat-agent-name', text: agent_name)
        expect(page).to have_css('.zammad-chat-message--agent', text: 'before the reload')
        expect(page).to have_css('.zammad-chat-message--customer', text: 'also before')
        expect(page).to have_css('.zammad-chat-input', text: 'not sent yet')
      end

      send_agent_message('after the reload')

      using_session :visitor do
        expect(page).to have_css('.zammad-chat-message--agent', text: 'after the reload')

        page.execute_script("window.location.hash = 'pricing'")
      end

      expect(page).to have_css('.active .chat-window .js-body', text: '#pricing')
    end

    it 'shows the latest messages when a long conversation is resumed' do
      start_chat

      message = (['A long conversation'] * 100).join(' ')
      send_agent_message(message)

      using_session :visitor do
        expect(page).to have_css('.zammad-chat-message--agent', text: message)

        refresh

        expect(page).to have_css('.zammad-chat-is-open .zammad-chat-message--agent', text: message)

        scroll = find('.zammad-chat-body').evaluate_script('({ top: this.scrollTop, height: this.scrollHeight, client: this.clientHeight })')
        expect(scroll['height']).to be > scroll['client']
        expect(scroll['height'] - scroll['client'] - scroll['top']).to be <= 1
      end
    end

    context 'with pasted and dropped content' do
      # The browser hands the widget what a visitor pastes or drops in the same events. An image
      #   is drawn in the page, of the given size and, with noise, hard to compress.
      def hand_over(event, width: nil, height: nil, noise: false, html: nil)
        page.execute_script(<<~JS, event, width, height, noise, html)
          const [event, width, height, noise, html] = arguments
          const input = document.querySelector('.zammad-chat-input')
          const transfer = new DataTransfer()
          const dispatch = () => {
            const rect = input.getBoundingClientRect()
            const init = { bubbles: true, cancelable: true, clientX: rect.left + 5, clientY: rect.top + 5 }

            input.focus()

            if (event === 'drop') {
              input.dispatchEvent(new DragEvent('drop', { ...init, dataTransfer: transfer }))
              return
            }

            // Firefox ignores the clipboardData given to the constructor of a ClipboardEvent.
            const paste = new ClipboardEvent('paste', init)
            Object.defineProperty(paste, 'clipboardData', { value: transfer })
            input.dispatchEvent(paste)
          }

          if (html) {
            transfer.setData('text/html', html)
            transfer.setData('text/plain', 'plain')
            dispatch()
            return
          }

          const canvas = document.createElement('canvas')
          canvas.width = width
          canvas.height = height
          const context = canvas.getContext('2d')

          if (noise) {
            const pixels = context.createImageData(width, height)
            for (let i = 0; i < pixels.data.length; i += 1) pixels.data[i] = (i % 4 === 3) ? 255 : Math.random() * 256
            context.putImageData(pixels, 0, 0)
          } else {
            context.fillStyle = '#c00'
            context.fillRect(0, 0, width, height)
          }

          canvas.toBlob((blob) => {
            transfer.items.add(new File([blob], 'image.png', { type: 'image/png' }))
            dispatch()
          }, 'image/png')
        JS
      end

      def agent_image_width
        page.evaluate_script("document.querySelector('.active .chat-window .chat-message--customer img').naturalWidth")
      end

      before { start_chat }

      it 'sends a dropped image as wide as it was', :aggregate_failures do
        using_session :visitor do
          hand_over('drop', width: 600, height: 100)

          expect(page).to have_css('.zammad-chat-input img')

          find('.zammad-chat-input').send_keys(:enter)

          expect(page).to have_css('.zammad-chat-message--customer img')
        end

        expect(page).to have_css('.active .chat-window .chat-message--customer img')
        expect(agent_image_width).to eq(600)
      end

      it 'sends a pasted image that is too wide reduced', :aggregate_failures do
        using_session :visitor do
          hand_over('paste', width: 1200, height: 300)

          expect(page).to have_css('.zammad-chat-input img')

          find('.zammad-chat-input').send_keys(:enter)
        end

        expect(page).to have_css('.active .chat-window .chat-message--customer img')
        expect(agent_image_width).to eq(920)
      end

      it 'sends pasted formatting without what it does not keep', :aggregate_failures do
        using_session :visitor do
          hand_over('paste', html: '<p style="color: red"><b>bold</b> <a href="https://example.com/x">linked</a></p><ul><li>item</li></ul><img src="https://example.com/y.png">')

          expect(page).to have_css('.zammad-chat-input li', text: 'item')

          find('.zammad-chat-input').send_keys(:enter)
        end

        within '.active .chat-window .chat-message--customer' do
          expect(page).to have_css('b', text: 'bold')
          expect(page).to have_css('li', text: 'item')
          expect(page).to have_text('linked')
          expect(page).to have_no_css('a, img, [style*="color"]')
        end
      end

      it 'sends an image of several megabytes', :aggregate_failures do
        using_session :visitor do
          hand_over('drop', width: 920, height: 10_000, noise: true)

          expect(page).to have_css('.zammad-chat-input img', wait: 30)
          expect(page.evaluate_script("document.querySelector('.zammad-chat-input img').src.length")).to be > 3.megabytes

          find('.zammad-chat-input').send_keys(:enter)
        end

        expect(page).to have_css('.active .chat-window .chat-message--customer img', wait: 60)
        expect(agent_image_width).to eq(920)
      end

      it 'shows an image of the agent within the bubble' do
        find('.active .chat-window .js-customerChatInput').execute_script(<<~JS)
          const canvas = document.createElement('canvas')
          canvas.width = 1500
          canvas.height = 200
          canvas.getContext('2d').fillRect(0, 0, 1500, 200)
          this.innerHTML = `<img src="${canvas.toDataURL('image/png')}">`
        JS
        click '.active .chat-window .js-send'

        using_session :visitor do
          expect(page).to have_css('.zammad-chat-message--agent img')

          widths = page.evaluate_script(<<~JS)
            (() => {
              const image = document.querySelector('.zammad-chat-message--agent img')
              return [image.naturalWidth, image.getBoundingClientRect().width, image.closest('.zammad-chat-message-body').getBoundingClientRect().width]
            })()
          JS

          expect(widths[0]).to eq(1500)
          expect(widths[1]).to be <= widths[2]
        end
      end
    end

    context 'with a phrase of the agent' do
      let(:agent_phrase) { 'Hello, how can I help you?' }

      it 'greets the visitor only once the agent accepted', :aggregate_failures do
        using_session :visitor do
          visit_website
          open_widget

          expect(page).to have_css('.zammad-chat-modal-text', text: 'Sie sind in der Warteliste auf Position 1.', wait: 20)
          expect(page).to have_no_css('.zammad-chat-message--agent')
        end

        accept_chat

        using_session :visitor do
          expect(page).to have_css('.zammad-chat-agent-name', text: agent_name)
          expect(page).to have_css('.zammad-chat-message--agent', text: 'Hello, how can I help you?', count: 1)
        end
      end
    end

    it 'keeps the visitors of both widgets on one waiting list, which moves for both on an accept', :aggregate_failures do
      create(:'chat/session', chat: topic, state: 'waiting')

      using_session :new_widget do
        visit_website
        open_widget

        expect(page).to have_css('.zammad-chat-modal-text', text: 'Sie sind in der Warteliste auf Position 2.', wait: 20)
      end

      using_session :old_widget do
        visit "/assets/chat/znuny-no-jquery.html?port=#{WS_PORT}"

        # The test page gives up waiting for an agent after six seconds.
        expect(page).to have_css('.zammad-chat')
        page.execute_script('chat.options.waitingListTimeout = 10; chat.waitingListTimeout.options.timeout = 10')
        click '.zammad-chat .js-chat-open'

        expect(page).to have_css('.zammad-chat-modal-text', text: 'Position 3', wait: 20)
      end

      # The first in the waiting list is the session without a widget.
      accept_chat

      using_session :new_widget do
        expect(page).to have_css('.zammad-chat-modal-text', text: 'Sie sind in der Warteliste auf Position 1.')
      end

      using_session :old_widget do
        expect(page).to have_css('.zammad-chat-modal-text', text: 'Position 2')
      end
    end

    it 'apologizes to a visitor whom no agent accepts in the waiting list time', :aggregate_failures do
      using_session :visitor do
        visit_website(waitingListTimeout: 0.1)
        open_widget

        expect(page).to have_css('.zammad-chat-modal-text', text: 'Verbinde')
        expect(page).to have_css('.zammad-chat-modal-text', text: 'Sie sind in der Warteliste auf Position 1.', wait: 20)
        expect(page).to have_css('.zammad-chat-modal-text', text: 'es dauert länger als erwartet', wait: 20)
        expect(page).to have_css('.js-restart', text: 'Neue Unterhaltung starten')
      end

      wait.until { Chat::Session.last.state == 'closed' }

      using_session :visitor do
        click '.js-restart'

        expect(page).to have_css('.zammad-chat.zammad-chat-is-shown:not(.zammad-chat-is-open)')
      end
    end

    it 'closes the chat of a visitor who does not respond in the inactive time, who can start another', :aggregate_failures do
      start_chat(inactiveTimeout: 0.1)

      send_agent_message('agent is asking')

      using_session :visitor do
        expect(page).to have_css('.zammad-chat-message--agent', text: 'agent is asking')
        expect(page).to have_css('.zammad-chat-modal-text', text: "Da Sie innerhalb der letzten 0.1 Minuten nicht reagiert haben, wurde Ihre Unterhaltung mit #{agent_name} geschlossen.", wait: 30)
      end

      expect(page).to have_css('.active .chat-window', text: 'closed the conversation')

      click '.active .chat-window .js-close'

      using_session :visitor do
        click '.js-restart'
        open_widget
      end

      accept_chat

      expect(page).to have_css('.active .chat-window .js-body')
    end
  end

  context 'with a website at another address than Zammad' do
    # The same server under its IP address is another origin to the browser. A made-up address
    #   would not do: browsers keep a public website from loading a script of the local network.
    let(:website)      { "https://#{Addrinfo.getaddrinfo(CAPYBARA_HOSTNAME, nil, :INET).first.ip_address}:#{CAPYBARA_PORT}" }
    let(:zammad)       { "#{app_host}:#{CAPYBARA_PORT}" }
    let(:website_file) { Rails.public_path.join('chat_widget_spec_website.html') }

    before do
      create(:'chat/agent', updated_by: agent, created_by: agent)

      website_file.write(<<~HTML)
        <!doctype html>
        <html lang="de">
          <body>
            <script src="#{zammad}/chat/widget.js"></script>
            <script>new ZammadChat({ chatId: #{topic.id} });</script>
          </body>
        </html>
      HTML
    end

    after { website_file.delete }

    it 'finds Zammad by the address of its script, with stylesheet and translations', :aggregate_failures do
      visit "#{website}/#{website_file.basename}"

      expect(page).to have_css('.zammad-chat.zammad-chat-is-shown')
      expect(page).to have_css('.zammad-chat-welcome-text', text: 'Chatte mit uns!')
      expect(find('.zammad-chat')).to match_style(position: 'fixed')
    end
  end

  context 'without an agent who is available' do
    it 'shows nothing, hides the button and tells the website why', :aggregate_failures do
      visit_website

      expect(page).to have_css('.js-error', text: 'Zammad Chat: No agent online')
      expect(page).to have_css('.open-zammad-chat.is-inactive.zammad-chat-is-hidden', visible: :all)
      expect(page).to have_no_css('.zammad-chat', visible: :all)
    end
  end
end
