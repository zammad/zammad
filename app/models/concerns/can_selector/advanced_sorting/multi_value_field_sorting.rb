# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module CanSelector
  class AdvancedSorting
    module MultiValueFieldSorting
      def calculate_sorting
        {
          order:  "#{meta_value_name} #{direction}",
          select: "#{value_positions} as #{meta_value_name}",
        }
      end

      private

      # Ranks by all positions, best first, so rows sharing the best value still have a defined order.
      # The column is varchar[] and the literal text[], array_position needs equal types.
      # Values without a known option have no position and are left out, like in the single value sorters.
      # NULLIF keeps rows without a ranked value together as NULL, an empty array would sort before all others.
      def value_positions
        "NULLIF(ARRAY(SELECT position FROM (#{positions}) AS positions WHERE position IS NOT NULL ORDER BY position), '{}')"
      end

      def positions
        "SELECT array_position(ARRAY[#{cached_sorted_ids}]::text[], value::text) AS position FROM unnest(#{adjusted_column}) AS value"
      end
    end
  end
end
