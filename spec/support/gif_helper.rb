# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module GIFHelper
  # A GIF that declares its sizes and holds no pixel data: a canvas, then frames of [left, top, width, height], each
  #   with a two-color table of its own where asked. A global color table and an extension in front of every frame
  #   are what a real GIF puts between its canvas and its first frame.
  def declared_gif(width, height, frames: [], local_color_table: false, global_color_table: false, extension: false)
    screen_flags = global_color_table ? "\x80".b : "\x00".b
    global_table = global_color_table ? ("\x00" * 6).b : ''.b
    flags        = local_color_table ? "\x80".b : "\x00".b
    table        = local_color_table ? ("\x00" * 6).b : ''.b
    graphic      = extension ? "\x21\xF9\x04\x00\x0A\x00\x00\x00".b : ''.b
    descriptors  = frames.map do |left, top, frame_width, frame_height|
      graphic + "\x2C".b + [left, top, frame_width, frame_height].pack('v4') + flags + table + "\x02\x01\x44\x00".b
    end

    'GIF89a'.b + [width, height].pack('v2') + screen_flags + "\x00\x00".b + global_table + descriptors.join + "\x3B".b
  end
end

RSpec.configure do |config|
  config.include GIFHelper
end
