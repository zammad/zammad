# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Answers the address that the snippets of websites name. Every page view of such a website asks,
#   so it runs without the session, the cookie and the checks of ApplicationController.
class ChatWidgetController < ActionController::Metal
  DIRECTORY = 'assets/chat/widget'.freeze
  MANIFEST  = Rails.public_path.join(DIRECTORY, 'manifest.json')

  # GET /chat/widget.js
  def show
    script = built_script

    if script
      self.status   = :found
      self.location = "/#{DIRECTORY}/#{script}"
      # Browsers keep the script itself for good, so this is how long an update takes to reach them.
      headers['Cache-Control'] = 'public, max-age=300'
    else
      self.status = :not_found
    end

    self.response_body = ''
  end

  private

  # The script carries a digest of its content in its name, which the build of the widget notes in
  #   its manifest. Read per request: outside production a build happens under a running process.
  def built_script
    return if !MANIFEST.exist?

    JSON.parse(MANIFEST.read).each_value.find { |entry| entry['isEntry'] }&.fetch('file')
  end
end
