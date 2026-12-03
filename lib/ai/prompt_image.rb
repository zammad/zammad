# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Turns stored image bytes into an image every AI provider accepts: PNG or JPEG, re-encoded without its metadata,
#   within the providers' limits, and typed by its content instead of the type it was stored with.
class AI::PromptImage
  MAX_WIDTH = 2_000
  # Anthropic rejects images with a longer side.
  MAX_SIDE = 8_000
  # Anthropic rejects images over 5 MB once encoded as base64.
  MAX_BYTES    = 3_750_000
  JPEG_QUALITY = 90

  # An animated GIF is read by its first frame, as the providers that take GIFs do.
  SOURCE_FORMATS = {
    'jpeg' => ->(head) { head.start_with?("\xFF\xD8\xFF".b) },
    'png'  => ->(head) { head.start_with?("\x89PNG".b) },
    'tiff' => ->(head) { head.start_with?("II*\x00".b, "MM\x00*".b) },
    'bmp'  => ->(head) { head.start_with?('BM'.b) },
    'webp' => ->(head) { head.start_with?('RIFF'.b) && head.byteslice(8, 4) == 'WEBP'.b },
    'gif'  => ->(head) { head.start_with?('GIF8'.b) },
  }.freeze

  # The leading bytes of SOURCE_FORMATS, which it checks more strictly.
  SIGNATURES = ["\xFF\xD8\xFF".b, "\x89PNG".b, "II*\x00".b, "MM\x00*".b, 'BM'.b, 'RIFF'.b, 'GIF8'.b].freeze

  MIME_TYPES = {
    'image/jpeg' => 'jpeg',
    'image/jpg'  => 'jpeg',
    'image/png'  => 'png',
    'image/tiff' => 'tiff',
    'image/bmp'  => 'bmp',
    'image/webp' => 'webp',
    'image/gif'  => 'gif',
  }.freeze

  # imlib2 builds the loaders of these formats only optionally, so a one-pixel sample tells whether it can read them.
  OPTIONAL_FORMAT_SAMPLES = {
    'tiff' => 'SUkqABYAAAB4nAEDAPz/////Bf0C/gwAAAEDAAEAAAABAAAAAQEDAAEAAAABAAAAAgEDAAMAAACsAAAAAwEDAAEAAAAIAAAABgEDAAEAAAACAAAAEQEEAAEAAAAIAAAAEgEDAAEAAAABAAAAFQEDAAEAAAADAAAAFgEDAAEAAACqCgAAFwEEAAEAAAAOAAAAHAEDAAEAAAABAAAAKAEDAAEAAAABAAAAAAAAAAgACAAIAA==',
    'bmp'  => 'Qk06AAAAAAAAADYAAAAoAAAAAQAAAAEAAAABABgAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAA////AA==',
    'webp' => 'UklGRkAAAABXRUJQVlA4WAoAAAAQAAAAAAAAAAAAQUxQSAIAAAAAAFZQOCAYAAAAMAEAnQEqAQABAAPAZCWkAANwAP7zBAAA',
    'gif'  => 'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
  }.freeze

  class Error < StandardError; end

  attr_reader :content

  def self.readable_mime_type?(mime_type)
    format = MIME_TYPES[mime_type.to_s.downcase]

    format.present? && readable_format?(format)
  end

  def self.readable_format?(format)
    sample = OPTIONAL_FORMAT_SAMPLES[format]
    return true if !sample

    @readable_formats ||= {}
    return @readable_formats[format] if @readable_formats.key?(format)

    @readable_formats[format] = begin
      Rszr::Image.load_data(Base64.decode64(sample)).width == 1
    rescue Rszr::Error
      false
    end
  end

  # Reads a fresh copy of the file: Store#content keeps the bytes on the record for as long as the caller holds it.
  def self.from_store(store)
    new(Store::File.find(store.store_file_id).content)
  end

  def initialize(content)
    @content = content.to_s.b
  end

  def data
    prepared[:data]
  end

  def media_type
    prepared[:media_type]
  end

  def base64
    Base64.strict_encode64(data)
  end

  private

  def prepared
    @prepared ||= prepare
  end

  def prepare
    raise Error, "unsupported format: #{content.byteslice(0, 4).inspect}" if !source_format

    Service::ImageProcessing::ValidateDecodable.execute(content:, signatures: SIGNATURES, pixels_max: Store::RESIZE_PIXELS_MAX) do |path|
      # Rszr.autorotate is set for the installed imlib2, so the EXIF orientation reaches the pixels before the metadata is dropped.
      image = Rszr::Image.load(path)

      fit!(image)
      encode(image, source_format)
    end
  rescue Service::ImageProcessing::ValidateDecodable::Error, Rszr::Error => e
    raise Error, e.message
  end

  def source_format
    @source_format ||= begin
      head = content.byteslice(0, 12)

      SOURCE_FORMATS.find { |_format, matches| matches.call(head) }&.first
    end
  end

  def fit!(image)
    scale = [1.0, MAX_WIDTH.fdiv(image.width), MAX_SIDE.fdiv([image.width, image.height].max)].min
    return if scale >= 1

    image.resize!([(image.width * scale).round, 1].max, [(image.height * scale).round, 1].max)
  end

  # PNG keeps text sharp, but a photo in PNG can exceed the limit: JPEG then, scaled down while it still does.
  def encode(image, format)
    if format != 'jpeg'
      png = image.save_data(format: 'png')
      return { data: png, media_type: 'image/png' } if png.bytesize <= MAX_BYTES

      image = flattened(image)
    end

    jpeg = image.save_data(format: 'jpeg', quality: JPEG_QUALITY)

    2.times do
      break if jpeg.bytesize <= MAX_BYTES

      image = image.resize(Math.sqrt(MAX_BYTES.fdiv(jpeg.bytesize)) * 0.9)
      jpeg  = image.save_data(format: 'jpeg', quality: JPEG_QUALITY)
    end
    raise Error, "image too large after scaling down: #{image.width}x#{image.height}" if jpeg.bytesize > MAX_BYTES

    { data: jpeg, media_type: 'image/jpeg' }
  end

  # JPEG has no transparency: transparent pixels would turn black and hide dark text.
  def flattened(image)
    return image if !image.alpha?

    Rszr::Image
      .new(image.width, image.height, background: Rszr::Color::White)
      .blend!(image, 0, 0)
  end
end
