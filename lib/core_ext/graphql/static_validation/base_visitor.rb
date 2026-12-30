# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

module GraphQL
  module StaticValidation
    class BaseVisitor
      # The gem builds a new class per query for a custom rule list, and YJIT keeps these classes alive.
      module ReuseClassForSameRules
        # Weak keys, so that rules replaced by a code reload are released.
        CLASSES = ObjectSpace::WeakKeyMap.new

        def including_rules(rules)
          CLASSES[rules] ||= super
        end
      end

      singleton_class.prepend ReuseClassForSameRules
    end
  end
end
