# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class VideoEmbed
  class Peertube < Backend
    def self.self_hosted?
      true
    end

    def embed_url
      "https://#{host}/videos/embed/#{id}"
    end

    def watch_url
      "https://#{host}/videos/watch/#{id}"
    end
  end
end
