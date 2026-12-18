# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

Zammad::Application.routes.draw do
  match '/chat/widget.js', to: 'chat_widget#show', via: :get, format: false
end
