# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class CoreWorkflow::Result::FillInEmpty < CoreWorkflow::Result::Backend
  def run
    return if skip?

    @result_object.result[:fill_in][field]  = fill_in_value
    @result_object.payload['params'][field] = @result_object.result[:fill_in][field]
    set_rerun
    true
  end

  def skip?
    return true if fill_in_value.blank?
    return true if params_set?
    return true if saved_set?
    return true if fill_in_set?

    false
  end

  # removed fields are not part of the form params, so the saved value counts (#5011)
  def saved_set?
    return false if @result_object.payload['params'].key?(field)

    @result_object.attributes.saved_only&.try(field).present?
  end

  def fill_in_value
    @perform_config['fill_in_empty']
  end

  def params_set?
    @result_object.payload['params'][field].present?
  end

  def fill_in_set?
    @result_object.result[:fill_in][field]
  end
end
