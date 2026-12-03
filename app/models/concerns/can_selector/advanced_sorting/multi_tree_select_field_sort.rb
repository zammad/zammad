# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module CanSelector
  class AdvancedSorting
    class MultiTreeSelectFieldSort < TreeSelectFieldSort
      include MultiValueFieldSorting

      data_type 'multi_tree_select'

      # The stored element order is arbitrary, so a raw column compare is wrong
      # for untranslated attributes as well.
      def self.only_for_translated_attributes?
        false
      end
    end
  end
end
