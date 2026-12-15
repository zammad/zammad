# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

source 'https://rubygems.org'

# core - base
ruby '3.4.13'
gem 'rails', '~> 8.1.0'
gem 'rake'

# core - rails additions
gem 'activerecord-import'
gem 'activerecord-session_store'
gem 'bootsnap', require: false
gem 'json'
gem 'parallel'

# core - application servers
gem 'puma', group: :puma

# core - supported ORMs
# The bundled libpq of the pg 1.7.1 binary gem needs glibc 2.34, which the SLES 15 build image does not have.
#   See https://github.com/ged/ruby-pg/issues/780.
gem 'pg', '~> 1.5', '>= 1.5.4', '<= 1.7.0', group: :postgres

# core - asynchrous task execution
gem 'benchmark' # undeclared delayed_job dependency
gem 'daemons'
gem 'delayed_job', git: 'https://github.com/zammad-deps/delayed_job', branch: 'threadsafe'
gem 'delayed_job_active_record', git: 'https://github.com/zammad-deps/delayed_job_active_record', branch: 'update-limit-143'

# core - command line interface
gem 'thor'

# core - websocket
gem 'em-websocket'
gem 'eventmachine'
gem 'hiredis-client'
# Action Cable's Redis pubsub adapter declares `gem 'redis', '>= 4', '< 6'`, so
#   activating redis 6 breaks every subscription broadcast at runtime.
#   Rails main already reimplemented the adapter on top of redis-client, but that
#   is not part of any 8.0.x release yet, so keep redis below 6 until we upgrade.
#   See https://github.com/rails/rails/blob/v8.0.5.1/actioncable/lib/action_cable/subscription_adapter/redis.rb#L5
gem 'redis', '< 6'

# core - password security
gem 'argon2'

# core - state machine
gem 'aasm'

# core - authorization
gem 'pundit'

# core - graphql handling
gem 'graphql'
gem 'graphql-batch', require: 'graphql/batch'
gem 'graphql-fragment_cache'

# core - image processing
gem 'rszr'

# core - use same timezone data on any host
gem 'tzinfo-data'

# performance - Memcached
gem 'dalli', require: false

# Vite is required by the web server
gem 'vite_rails'

# asset handling - config.assets for pipeline
gem 'sprockets-rails'

# Only load gems for asset compilation if they are needed to avoid
#   having unneeded runtime dependencies like NodeJS.
group :assets do
  # asset handling - javascript execution for e.g. linux
  gem 'execjs', require: false

  # asset handling - coffee-script
  gem 'coffee-rails', require: false

  # asset handling - frontend templating
  gem 'eco', require: false

  # asset handling - SASS
  # We cannot use sassc-rails, as it can lead to crashes on modern platforms like CentOS 9.
  # See https://jcmaciel.com/apple-silicon-ruby-on-rails-crash-segfault-sassc/
  #     https://github.com/sass/sassc-ruby/issues/197
  # Use dartsass-rails which uses Dart Sass (no sassc dependency).
  gem 'dartsass-rails', require: false

  # asset handling - pipeline
  gem 'sprockets', '~> 4', require: false
  gem 'terser', require: false

  gem 'autoprefixer-rails', require: false
end

# authentication - provider
gem 'doorkeeper'
gem 'oauth2'

# authentication - two factor
gem 'rotp', require: false
gem 'webauthn', require: false

# authentication - third party
gem 'omniauth-rails_csrf_protection'

# authentication - third party providers
gem 'omniauth-facebook'
gem 'omniauth-github'
gem 'omniauth-gitlab'
gem 'omniauth-google-oauth2'
gem 'omniauth-linkedin-oauth2'
gem 'omniauth-microsoft-office365'
gem 'omniauth_openid_connect'
gem 'omniauth-saml'
gem 'omniauth-twitter'
gem 'omniauth-weibo-oauth2'

# Rate limiting
gem 'rack-attack'

# feature - MCP server
gem 'mcp', '~> 1.8', '>= 1.8.1'

# channels
gem 'koala'
gem 'telegram-bot-ruby'
gem 'whatsapp_sdk'

# channels - email additions
gem 'email_address'
gem 'htmlentities'
gem 'mail'
gem 'mime-types'
gem 'rchardet', '>= 1.8.0'

# networking libraries were removed from stdlib in ruby 3.1..
gem 'net-http', require: false
gem 'net-imap', require: false
gem 'net-pop',  require: false
gem 'net-smtp', require: false

# convert from punycode ACE strings to unicode UTF-8 strings and visa versa
gem 'simpleidn'

# feature - business hours
gem 'biz'

# feature - signature diffing
gem 'diffy'

# feature - excel output
gem 'write_xlsx', require: false

# feature - csv import/export
gem 'csv', require: false

# feature - device logging
gem 'browser'

# feature - iCal export
gem 'icalendar'
gem 'icalendar-recurrence'

# feature - phone number formatting
gem 'telephone_number'

# feature - SMS
gem 'messagebird-rest'
gem 'twilio-ruby', require: false

# feature - ordering
gem 'acts_as_list'

# integrations
gem 'clearbit', require: false
gem 'net-ldap'
gem 'zendesk_api', require: false

# integrations - exchange
gem 'autodiscover', git: 'https://github.com/zammad-deps/autodiscover', require: false
gem 'viewpoint', require: false

# integrations - S/MIME
gem 'openssl'

# Translation sync
gem 'byk', require: false
gem 'PoParser', require: false

# Simple storage
gem 'aws-sdk-s3', require: false

# Debugging and profiling
gem 'pry-rails'
gem 'pry-remote'
gem 'pry-rescue'
gem 'pry-stack_explorer'
gem 'pry-theme'

# monitoring / system report
gem 'macaddr'

# watch file changes (also relevant for graphql generation in context of CDs)
gem 'listen'

# web push notifications
gem 'web-push'

# language detection
gem 'cld'

# CLDR wrapper for i18n and l10n
gem 'twitter_cldr'

# AI integration
gem 'elasticsearch', '8.11.2', require: false

# Gems used only for develop/test and not required
# in production environments by default.
group :development, :test do

  # test frameworks
  gem 'rspec_junit_formatter'
  gem 'rspec-rails'
  gem 'rspec-retry'
  gem 'shoulda-matchers'

  # for testing Pundit authorisation policies in RSpec
  gem 'pundit-matchers'

  # UI tests w/ Playwright. playwright-ruby-client is pulled in by the driver;
  #   it is declared here so Renovate sees it and can keep it in lockstep with
  #   the playwright npm package.
  gem 'capybara'
  gem 'capybara-playwright-driver'
  gem 'playwright-ruby-client'

  # code QA
  gem 'brakeman', require: false
  gem 'bundler-audit', require: false
  gem 'overcommit', require: false
  gem 'rubocop', require: false
  gem 'rubocop-capybara', require: false
  gem 'rubocop-factory_bot', require: false
  gem 'rubocop-faker', require: false
  gem 'rubocop-graphql', require: false
  gem 'rubocop-inflector', require: false
  gem 'rubocop-performance', require: false
  gem 'rubocop-rails', require: false
  gem 'rubocop-rake', require: false
  gem 'rubocop-rspec', require: false
  gem 'rubocop-rspec_rails', require: false

  # generate random test data
  gem 'factory_bot_rails'
  gem 'faker'

  # mock http calls
  gem 'webmock'

  # record and replay TCP/HTTP transactions
  gem 'tcr', require: false
  gem 'vcr', require: false

  # handle deprecations in core and addons
  gem 'deprecation_toolkit'

  # image comparison in tests
  gem 'chunky_png'

  # Slack helper for testing
  gem 'slack-ruby-client', require: false

  # Self-signed localhost certificates for puma / capybara.
  gem 'localhost'

  # Debugging and profiling
  gem 'pry-doc', require: false # This gem is very large, so don't include it in production.

  # editor support - language server
  # Listed here so that the Ruby LSP uses the project bundle directly instead of
  #   generating and maintaining its own custom bundle in .ruby-lsp/.
  gem 'debug', require: false, platforms: :mri
  gem 'ruby-lsp', require: false
  gem 'ruby-lsp-rails', require: false
  gem 'ruby-lsp-rspec', require: false
end

# To permanently extend Zammad with additional gems, you can specify them in Gemfile.local.
Dir['Gemfile.local*'].each do |file|
  eval_gemfile file
end
