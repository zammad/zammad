# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module RuboCop
  module Cop
    module Zammad
      # Rails ignores limit: 3 on timestamps (migrations from 6.0 on) and on
      # datetime columns (from 7.0 on) and creates them with a precision of 6.
      #
      #   good:
      #
      #     change_column :smime_certificates, :not_after_at, :datetime, precision: 3
      #
      #     create_table :sessions do |t|
      #       t.timestamps precision: 3, null: false
      #     end
      #
      #   bad:
      #
      #     change_column :smime_certificates, :not_after_at, :datetime, limit: 3
      #
      #     create_table :sessions do |t|
      #       t.timestamps null: false
      #     end
      class ExistsDateTimePrecision < Base
        extend AutoCorrector

        MSG = 'Columns of type :datetime, :timestamp and :timestamps need precision: 3 (Rails ignores limit: 3 on :datetime and :timestamps).'.freeze

        RESTRICT_ON_SEND = %i[add_column change_column add_timestamps timestamps datetime timestamp column change].freeze

        def_node_matcher :column?, <<~PATTERN
          {
            (send _ {:add_column :change_column} _ _ (sym {:datetime :timestamp}) ...)
            (send _ :add_timestamps _ ...)
            (send lvar {:column :change} _ (sym {:datetime :timestamp}) ...)
            (send lvar {:timestamps :datetime :timestamp} ...)
          }
        PATTERN

        def_node_matcher :table_variable, <<~PATTERN
          (block (send _ {:create_table :change_table :create_join_table} ...) (args (arg $_)) _)
        PATTERN

        def_node_matcher :option, <<~PATTERN
          (send ... (hash <$(pair (sym %1) _) ...>))
        PATTERN

        def_node_matcher :string_key?, <<~PATTERN
          (send ... (hash <(pair (str {"precision" "limit"}) _) ...>))
        PATTERN

        def_node_matcher :kwsplat?, <<~PATTERN
          (send ... (hash <kwsplat ...>))
        PATTERN

        def_node_matcher :three?, <<~PATTERN
          (pair _ (int 3))
        PATTERN

        def on_send(node)
          return if !column?(node)
          return if node.receiver&.lvar_type? && !table_variable?(node.receiver)

          precision = option(node, :precision)
          # A double splat after the pair can override its value.
          return if precision && three?(precision) && precision.right_siblings.none?(&:kwsplat_type?)

          add_offense(node) do |corrector|
            next if precision || string_key?(node) || kwsplat?(node)

            add_precision(corrector, node)
          end
        end

        private

        def table_variable?(receiver)
          name    = receiver.children.first
          scope   = receiver.each_ancestor(:block).find { |block| block.argument_list.any? { |arg| arg.name == name } }

          scope && table_variable(scope) == name
        end

        def add_precision(corrector, node)
          limit   = option(node, :limit)
          options = node.last_argument if node.last_argument&.hash_type?

          if limit
            rename_limit(corrector, limit)
          elsif options&.children&.any?
            corrector.insert_before(options.children.first, 'precision: 3, ')
          elsif options
            corrector.replace(options, '{ precision: 3 }')
          elsif node.arguments?
            corrector.insert_after(node.last_argument, ', precision: 3')
          elsif node.parenthesized?
            corrector.insert_after(node.loc.begin, 'precision: 3')
          else
            corrector.insert_after(node.loc.selector, ' precision: 3')
          end
        end

        def rename_limit(corrector, limit)
          return if !three?(limit)

          corrector.replace(limit.key, limit.colon? ? 'precision' : ':precision')
        end
      end
    end
  end
end
