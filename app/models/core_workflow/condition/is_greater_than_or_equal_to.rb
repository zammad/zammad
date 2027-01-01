# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class CoreWorkflow::Condition::IsGreaterThanOrEqualTo < CoreWorkflow::Condition::BaseOperator
  def check_operator
    :>=
  end
end
