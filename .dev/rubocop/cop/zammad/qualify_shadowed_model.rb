# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'digest'

module RuboCop
  module Cop
    module Zammad
      # A model named inside a namespace resolves to a constant of the same name in that namespace as soon as one
      #   exists, e.g. `Group` inside `module Gql::Mutations` to `Gql::Mutations::Group` once a group mutation is added.
      #   Constants of the innermost class or module are left alone, as naming its own nested constant is intended.
      #
      # @example
      #   # bad
      #   module Gql::Mutations
      #     class User::Update < BaseMutation
      #       def resolve(group_id:) = Group.find(group_id)
      #     end
      #   end
      #
      #   # good
      #   module Gql::Mutations
      #     class User::Update < BaseMutation
      #       def resolve(group_id:) = ::Group.find(group_id)
      #     end
      #   end
      class QualifyShadowedModel < Base
        extend AutoCorrector

        MSG = '`%{name}` resolves to `%{namespace}::%{name}` here, not to the model. Use `::%{name}`.'.freeze

        ROOT = File.expand_path('../../../..', __dir__)

        # The namespaces with constants of model names, by the directory they are loaded from.
        NAMESPACE_DIRECTORIES = {
          'FormUpdater' => 'app/models/form_updater',
          'Gql'         => 'app/graphql/gql',
          'Service'     => 'app/services/service',
        }.freeze

        # Read once per path for all files of a run.
        PATH_EXISTS = Hash.new { |paths, path| paths[path] = File.exist?(path) }

        # RuboCop caches the result of a file by its content, but a new model or namespace changes it as well.
        def self.inventory_checksum
          @inventory_checksum ||= build_inventory_checksum
        end

        def self.build_inventory_checksum
          paths = ['app/models/*.rb', *NAMESPACE_DIRECTORIES.values.map { |directory| "#{directory}/**/*" }]

          Digest::SHA256.hexdigest(paths.flat_map { |pattern| Dir.glob(pattern, base: ROOT) }.sort.join("\n"))
        end

        def external_dependency_checksum
          self.class.inventory_checksum
        end

        def on_const(node)
          return if !node.namespace.nil? || namespace_of_another_constant?(node) || defined_name?(node)

          name = node.short_name.to_s
          return if !path_exists?("app/models/#{underscore(name)}.rb")

          scopes = lexical_scopes(node)
          index  = shadowing_index(scopes, name)
          return if !index || defined_in_nearer_scope?(scopes[(index + 1)..], name, node)

          namespace = scopes[index].first

          add_offense(node, message: format(MSG, name:, namespace:)) do |corrector|
            corrector.replace(node, "::#{name}")
          end
        end

        private

        def namespace_of_another_constant?(node)
          node.parent&.const_type? && node.parent.namespace.equal?(node)
        end

        def defined_name?(node)
          node.parent&.type?(:class, :module) && node.parent.identifier.equal?(node)
        end

        # A constant a nearer class or module defines is found before the namespace. In its body the definition must
        #   come first, a method runs only after the whole body. A nested class or module exists from its name on,
        #   its own body included.
        def defined_in_nearer_scope?(scopes, name, node)
          scopes.any? do |(_, scope)|
            deferred   = node.each_ancestor(:def, :defs).any? { |definition| definition.each_ancestor.include?(scope) }
            statements = scope.body&.begin_type? ? scope.body.children : [scope.body]

            statements.any? do |statement|
              defines?(statement, name.to_sym) && (deferred || defined_from(statement) <= node.source_range.begin_pos)
            end
          end
        end

        def defined_from(statement)
          statement.type?(:class, :module) ? statement.identifier.source_range.end_pos : statement.source_range.end_pos
        end

        def defines?(statement, name)
          case statement&.type
          when :casgn
            statement.namespace.nil? && statement.name == name
          when :class, :module
            statement.identifier.namespace.nil? && statement.identifier.short_name == name
          else
            false
          end
        end

        # The nearest enclosing namespace, apart from the innermost one, with a constant of the name.
        def shadowing_index(scopes, name)
          scopes[...-1].rindex do |(scope_name, _)|
            directory = namespace_directory(scope_name)

            directory && (path_exists?("#{directory}/#{underscore(name)}") || path_exists?("#{directory}/#{underscore(name)}.rb"))
          end
        end

        # The full names of the enclosing classes and modules with their nodes, outermost first.
        def lexical_scopes(node)
          node.each_ancestor(:class, :module).to_a.reverse.each_with_object([]) do |scope, scopes|
            name = scope.identifier.source
            name = scopes.empty? || name.start_with?('::') ? name.delete_prefix('::') : "#{scopes.last.first}::#{name}"

            scopes << [name, scope]
          end
        end

        def namespace_directory(scope)
          root, *path = scope.split('::')
          return if !NAMESPACE_DIRECTORIES.key?(root)

          [NAMESPACE_DIRECTORIES[root], *path.map { |segment| underscore(segment) }].join('/')
        end

        def path_exists?(path)
          PATH_EXISTS[File.join(ROOT, path)]
        end

        def underscore(name)
          name.gsub(%r{([A-Z\d]+)([A-Z][a-z])}, '\1_\2').gsub(%r{([a-z\d])([A-Z])}, '\1_\2').downcase
        end
      end
    end
  end
end
