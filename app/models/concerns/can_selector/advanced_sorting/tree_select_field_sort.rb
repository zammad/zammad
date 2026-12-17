# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module CanSelector
  class AdvancedSorting
    class TreeSelectFieldSort < BaseSelectFieldSort
      data_type 'tree_select'

      def self.applicable?(input, locale, object)
        applicable = super
        return false if !applicable
        return true if !only_for_translated_attributes?

        attr = ObjectManager::Attribute.get(object: object.name, name: column_name(input, object))
        return false if !attr.data_option[:translate]

        true
      end

      def self.only_for_translated_attributes?
        true
      end

      def initialize(input, locale, object)
        super

        raise "#{self.class.name} can only be used with translatable fields" if self.class.only_for_translated_attributes? && !translate?
      end

      private

      def translate(names_and_ids)
        names_and_ids.map! do |name, id|
          [name, id, translate? ? translate_path(name) : name]
        end

        names_and_ids
      end

      def translate_path(name)
        parts = name.split('::')

        Translation.translate_all(locale, *parts).values.join('::')
      end

      def sort(names_and_ids)
        locale_object = Locale.find_by(locale:)

        if !locale_object
          names_and_ids.sort_by!(&:first)
          return names_and_ids
        end

        comparator = TwitterCldr::Collation::Collator.new(locale_object.cldr_language_code)

        names_and_ids.sort { |a, b| comparator.compare(a.third, b.third) }
      end
    end
  end
end
