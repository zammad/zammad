# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::ImageProcessing::ValidateDecodable < Service::Base
  class Error < StandardError; end
  class UnsupportedFormatError < Error; end
  class EmptyImageError < UnsupportedFormatError; end
  class OversizedError < Error; end

  attr_reader :content, :signatures, :pixels_max, :block

  # @param content [String] binary image content
  # @param signatures [Array<String>] accepted leading bytes of the content
  # @param pixels_max [Integer] accepted number of pixels
  # @yieldparam path [String] temporary file holding the validated content, removed afterwards
  # @return the result of the block, true without one
  def initialize(content:, signatures:, pixels_max:, &block)
    @content    = content
    @signatures = signatures
    @pixels_max = pixels_max
    @block      = block
  end

  def execute
    raise_unsupported_format if !supported_format?
    raise_oversized if declared_gif_pixels.to_i > pixels_max

    Tempfile.create(binmode: true) do |file|
      file.write(content)
      file.close

      pixel_count = pixels(file.path)

      raise_unsupported_format(EmptyImageError) if pixel_count.zero?
      raise_oversized if pixel_count > pixels_max

      block ? block.call(file.path) : true
    end
  end

  private

  def supported_format?
    content.to_s.byteslice(0, signatures.map(&:bytesize).max.to_i).b.start_with?(*signatures)
  end

  def pixels(path)
    # Header-only load: autorotate would turn!/flop! the image during load and decode it in full before the check.
    image = Rszr::Image.load(path, autorotate: false)

    image.width * image.height
  rescue Rszr::LoadError
    raise_unsupported_format
  end

  # imlib2 decodes a GIF's frames even when only its size is read, so the sizes its header declares are checked first.
  def declared_gif_pixels
    return if !GIFFrameSizes.gif?(content)

    GIFFrameSizes.new(content).max_pixels
  rescue GIFFrameSizes::Error
    raise_unsupported_format
  end

  def raise_oversized
    raise OversizedError, __('Image exceeds the maximum resizable pixel count.')
  end

  def raise_unsupported_format(error_class = UnsupportedFormatError)
    raise error_class, __('Content is not a resizable image.')
  end
end
