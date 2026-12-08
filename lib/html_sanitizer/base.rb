# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class HtmlSanitizer
  class Base
    def with_timeout(string, &)
      Timeout.timeout(PROCESSING_TIMEOUT, &)
    rescue Timeout::Error
      Rails.logger.error "Could not process string via #{self.class.name} in #{PROCESSING_TIMEOUT} seconds. Current state: #{string}"
      UNPROCESSABLE_HTML_MSG
    rescue => e
      return UNPROCESSABLE_HTML_MSG if e.is_a?(ArgumentError) && e.message == 'Document tree depth limit exceeded'

      raise e
    end

    # Scrubs until the HTML no longer changes, since parsing scrubbed HTML again can create new nodes.
    # Returns the document of the last pass, so a following scrubber can run on it without another parse.
    def scrub_until_unchanged(string, scrubber)
      loop do
        document = ScrubHtml.new(string, scrubber).scrub!
        html     = document.to_html
        return document if html == string

        string = html
      end
    end
  end
end
