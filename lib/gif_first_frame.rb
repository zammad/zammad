# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# imlib2 can decode the entire animation even when reading dimensions. Give it a GIF ending after the first image.
class GIFFirstFrame
  SCREEN_DESCRIPTOR_END = 13
  TRAILER               = "\x3B".b
  IMAGE_SEPARATOR       = 0x2C
  EXTENSION_INTRODUCER  = 0x21
  COLOR_TABLE_FLAG      = 0x80

  class Error < StandardError; end
  class OversizedError < Error; end

  attr_reader :content

  # giflib, which imlib2 reads GIFs with, checks these three bytes only.
  def self.gif?(content)
    content.to_s.byteslice(0, 3) == 'GIF'
  end

  def initialize(content)
    raise Error if !self.class.gif?(content) || content.bytesize < SCREEN_DESCRIPTOR_END

    @content = content
  end

  def extract(pixels_max:)
    width, height, flags = content.unpack('@6vvC')
    raise OversizedError if width * height > pixels_max

    position = first_image_position(flags)
    descriptor = content.byteslice(position + 1, 9)
    raise Error if descriptor.bytesize != 9

    left, top, frame_width, frame_height, flags = descriptor.unpack('vvvvC')
    raise OversizedError if [width, left + frame_width].max * [height, top + frame_height].max > pixels_max

    # Skip the image descriptor, local color table and LZW minimum code size.
    frame_end = after_sub_blocks(position + 10 + color_table_size(flags) + 1)
    content.byteslice(0, frame_end) << TRAILER
  end

  private

  def first_image_position(screen_flags)
    position = SCREEN_DESCRIPTOR_END + color_table_size(screen_flags)
    position = after_sub_blocks(position + 2) while content.getbyte(position) == EXTENSION_INTRODUCER
    raise Error if content.getbyte(position) != IMAGE_SEPARATOR

    position
  end

  def color_table_size(flags)
    return 0 if flags.nobits?(COLOR_TABLE_FLAG)

    3 * (2**((flags & 0x07) + 1))
  end

  def after_sub_blocks(position)
    loop do
      length = content.getbyte(position)
      raise Error if length.nil?

      position += 1 + length
      return position if length.zero?
    end
  end
end
