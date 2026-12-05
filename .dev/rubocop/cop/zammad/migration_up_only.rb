# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module RuboCop
  module Cop
    module Zammad
      # Migrations only run forward, see .dev/agent_docs/database_migrations.md.
      class MigrationUpOnly < Base
        extend AutoCorrector

        MSG_CHANGE  = 'Use `def up` instead of `def change`: migrations only run forward.'.freeze
        MSG_DOWN    = 'Remove `def %{name}`: migrations only run forward.'.freeze
        MSG_MISSING = 'Add `def up`: without it the migration changes nothing and is still recorded as run.'.freeze

        # Migrations created before the rule keep their `change` and `down`.
        MIGRATION_THRESHOLD = 20261203000000 # rubocop:disable Style/NumericLiterals

        def on_class(node)
          return if !migration_class?(node) || old_migration?

          instance_methods = statements(node).select(&:def_type?)
          methods          = instance_methods + class_methods(node)

          has_up  = methods.any? { |method| method.method?(:up) }
          # Rails never calls a class-level change.
          changes = instance_methods.select { |method| method.method?(:change) }

          add_offense(node.identifier, message: MSG_MISSING) if !has_up && changes.empty?

          changes.each { |change| add_change_offense(change, correctable: !has_up) }
          methods.select { |method| method.method?(:down) }.each { |down| add_down_offense(down) }
        end

        private

        def add_change_offense(node, correctable:)
          add_offense(node.loc.name, message: MSG_CHANGE) do |corrector|
            # Renaming would leave two up methods, of which only one runs.
            next if !correctable

            corrector.replace(node.loc.name, 'up')
          end
        end

        def add_down_offense(node)
          name = node.defs_type? ? 'self.down' : 'down'

          add_offense(node.loc.name, message: format(MSG_DOWN, name: name))
        end

        # Rails runs a class-level up, and a class-level down on rollback.
        def class_methods(klass)
          statements(klass).flat_map do |statement|
            if statement.defs_type?
              statement.receiver.self_type? ? [statement] : []
            elsif class_self_block?(statement)
              statements(statement).select(&:def_type?)
            else
              []
            end
          end
        end

        def class_self_block?(node)
          node.sclass_type? && node.identifier.self_type?
        end

        def statements(node)
          body = node.body
          return [] if !body

          children = body.begin_type? ? body.children : [body]

          # An inline modifier such as `public def down` wraps the def in a call.
          children.map { |child| (child.send_type? && child.def_modifier) || child }
        end

        def migration_class?(klass)
          superclass = klass.parent_class
          return false if !superclass&.send_type?

          superclass.receiver&.const_name == 'ActiveRecord::Migration'
        end

        def old_migration?
          timestamp = File.basename(processed_source.file_path)[%r{\A\d+}]
          return false if !timestamp

          timestamp.to_i < MIGRATION_THRESHOLD
        end
      end
    end
  end
end
