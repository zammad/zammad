# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Auth::Sso::LoginSource
  ANY = 'any'.freeze

  # Ordered as before the source could be selected: the first login is used when the sources only differ in case.
  SOURCES = {
    'remote_user_variable'    => { display_name: 'REMOTE_USER',      read: ->(request) { request.env['REMOTE_USER'] } },
    'remote_user_header'      => { display_name: 'Remote-User',      read: ->(request) { request.env['HTTP_REMOTE_USER'] } },
    'x_forwarded_user_header' => { display_name: 'X-Forwarded-User', read: ->(request) { request.headers['X-Forwarded-User'] } },
  }.freeze

  def self.valid?(identifier)
    identifier == ANY || SOURCES.key?(identifier)
  end

  def self.display_name(identifier)
    SOURCES.dig(identifier, :display_name)
  end

  # An unknown identifier yields no logins, so the sign-in is refused instead of falling back to all sources.
  def self.logins(identifier, request)
    sources = identifier == ANY ? SOURCES.values : [SOURCES[identifier]].compact

    sources.filter_map { |source| source[:read].call(request).presence }
  end
end
