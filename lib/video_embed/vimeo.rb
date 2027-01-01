# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class VideoEmbed
  class Vimeo < Backend
    def embed_url
      "https://player.vimeo.com/video/#{id}"
    end
  end
end
