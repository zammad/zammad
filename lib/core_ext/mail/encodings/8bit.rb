# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

module Mail
  module Encodings
    class EightBit
      def self.decode(str)
        ::Mail::Utilities.to_lf str
      end

      def self.encode(str)
        ::Mail::Utilities.to_crlf str
      end
    end
  end
end
