# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class HtmlSanitizer
  module Scrubber
    class Base < Loofah::Scrubber
      HTML_DECODABLE = {
        '&amp;'  => '&',
        '&lt;'   => '<',
        '&gt;'   => '>',
        '&quot;' => '"',
        '&nbsp;' => ' '
      }.freeze

      HTML_DECODABLE_REGEXP = Regexp.union(HTML_DECODABLE.keys).freeze

      protected

      def html_decode(string)
        string.gsub HTML_DECODABLE_REGEXP, HTML_DECODABLE
      end

      def sanitize_attachment_disposition(url)
        uri = URI(url)

        if uri.host == fqdn && uri.query.present?
          # Binary keeps percent-encoded bytes that are not valid UTF-8 as they are.
          params = URI.decode_www_form(uri.query, Encoding::BINARY)
                      .map { |key, value| [key, key == 'disposition' ? 'attachment' : value] }
          uri.query = URI.encode_www_form(params)
        end

        uri.to_s
      rescue
        # Scheme classes of other gems raise more than URI::Error, e.g. URI::GID a NoMethodError.
        url
      end

      def fqdn
        @fqdn ||= Setting.get('fqdn')
      end
    end
  end
end
