# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module Service
  class SystemAssets
    class ProductLogo
      PRODUCT_LOGO_RESIZED = 2
      PRODUCT_LOGO_RAW     = 1

      PRODUCT_LOGO_FIT_WIDTH  = 200
      PRODUCT_LOGO_FIT_HEIGHT = 100

      # Image types which browsers render, kept as they are without decoding them.
      PRODUCT_LOGO_KEPT_TYPES = %w[image/avif image/bmp image/gif image/svg+xml image/vnd.microsoft.icon image/webp].freeze

      def self.sendable_asset
        if (asset = custom_logo)
          return SendableAsset.new(
            content:  asset.content,
            filename: asset.filename,
            type:     asset.preferences['Content-Type']
          )
        end

        SendableAsset.new(
          content:  Rails.public_path.join('assets/images/logo.svg').read,
          filename: 'logo.svg',
          type:     'image/svg+xml'
        )
      end

      def self.store_logo(file)
        clear_all

        store_one PRODUCT_LOGO_RAW, file, 'logo_raw'

        Time.current.to_i
      end

      def self.store(logo, logo_resize = nil)
        return if !logo && !logo_resize

        if logo&.match?(%r{<svg}i)
          return store_logo({ content: logo, mime_type: 'image/svg+xml' })
        end

        begin
          raw_preprocessed     = preprocess_image(logo) if logo
          resized_preprocessed = logo_resize ? preprocess_image(logo_resize) : resize_image(raw_preprocessed)
        rescue Rszr::LoadError, Rszr::TransformationError, Service::ImageProcessing::ValidateDecodable::Error
          return
        end

        clear_all

        raw     = store_one PRODUCT_LOGO_RAW,     raw_preprocessed,     'logo_raw'
        resized = store_one PRODUCT_LOGO_RESIZED, resized_preprocessed, 'logo'

        Time.current.to_i if resized || raw
      end

      # Only PNG and JPEG images are decoded, the other accepted image types are kept as they are.
      def self.preprocess_image(content)
        mime_type = ImageHelper.mime_type(content)

        if Store.resizable_mime?(mime_type)
          Service::ImageProcessing::ValidateDecodable.execute(content:, signatures: Store::RESIZABLE_SIGNATURES, pixels_max: Store::RESIZE_PIXELS_MAX)
        elsif PRODUCT_LOGO_KEPT_TYPES.exclude?(mime_type)
          raise Service::ImageProcessing::ValidateDecodable::UnsupportedFormatError
        end

        { content:, mime_type: }
      end
      private_class_method :preprocess_image

      def self.resize_image(file)
        return if !Store.resizable_mime?(file[:mime_type])

        image = Rszr::Image.load_data(file[:content]).resize(PRODUCT_LOGO_FIT_WIDTH, PRODUCT_LOGO_FIT_HEIGHT)

        { content: image.save_data, mime_type: "image/#{image.format}" }
      end
      private_class_method :resize_image

      def self.custom_logo
        [PRODUCT_LOGO_RESIZED, PRODUCT_LOGO_RAW]
          .lazy
          .map { |elem| Store.list(object: 'System::Logo', o_id: elem).first }
          .find(&:present?)
      end
      private_class_method :custom_logo

      def self.preprocess(data)
        return if !data&.match? %r{^data:image}i

        ImageHelper.data_url_attributes(data)
      end
      private_class_method :preprocess

      def self.clear_all
        [PRODUCT_LOGO_RAW, PRODUCT_LOGO_RESIZED].each do |elem|
          Store.remove(object: 'System::Logo', o_id: elem)
        end
      end
      private_class_method :clear_all

      def self.store_one(o_id, file, filename)
        return if !file

        Store.create!(
          object:        'System::Logo',
          o_id:          o_id,
          data:          file[:content],
          filename:      filename,
          preferences:   {
            'Content-Type' => file[:mime_type]
          },
          created_by_id: 1,
        )
      end
      private_class_method :store_one
    end
  end
end
