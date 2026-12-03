# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Reads the sizes a GIF declares — its canvas and the extent of each frame — from its block structure, without
#   decoding any pixels.
class GIFFrameSizes
  # giflib, which imlib2 reads GIFs with, checks these three bytes only.
  SIGNATURE = 'GIF'.b

  SCREEN_DESCRIPTOR_END = 13
  IMAGE_SEPARATOR       = 0x2C
  EXTENSION_INTRODUCER  = 0x21
  COLOR_TABLE_FLAG      = 0x80

  class Error < StandardError; end

  attr_reader :content

  def self.gif?(content)
    content.to_s.b.start_with?(SIGNATURE)
  end

  # @param content [String] the bytes of a GIF
  def initialize(content)
    @content = content.to_s.b
  end

  # The largest number of pixels the canvas or a frame spans, counted from the canvas's corner.
  #
  # @return [Integer]
  # @raise [Error] for content that is no GIF
  def max_pixels
    raise Error, 'no GIF header' if !self.class.gif?(content) || content.bytesize < SCREEN_DESCRIPTOR_END

    width, height, flags = content.unpack('@6vvC')

    max = width * height
    each_frame_extent(SCREEN_DESCRIPTOR_END + color_table_size(flags)) { |frame_width, frame_height| max = [max, frame_width * frame_height].max }

    max
  end

  private

  # A truncated or broken GIF ends the walk: what follows cannot be decoded either.
  def each_frame_extent(position)
    while (introducer = content.getbyte(position))
      case introducer
      when IMAGE_SEPARATOR
        descriptor = content.byteslice(position + 1, 9)
        break if descriptor.to_s.bytesize < 9

        left, top, width, height, flags = descriptor.unpack('vvvvC')
        yield left + width, top + height

        # The descriptor, its color table and the byte of the LZW minimum code size.
        position = after_sub_blocks(position + 10 + color_table_size(flags) + 1)
      when EXTENSION_INTRODUCER
        position = after_sub_blocks(position + 2)
      else
        break
      end
    end
  end

  def color_table_size(flags)
    return 0 if flags.nobits?(COLOR_TABLE_FLAG)

    3 * (2**((flags & 0x07) + 1))
  end

  def after_sub_blocks(position)
    while (length = content.getbyte(position))
      position += 1 + length
      break if length.zero?
    end

    position
  end
end
