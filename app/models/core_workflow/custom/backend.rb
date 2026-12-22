# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class CoreWorkflow::Custom::Backend
  def initialize(condition_object:, result_object:)
    @condition_object = condition_object
    @result_object    = result_object
  end

  def saved_attribute_match?
    false
  end

  def selected_attribute_match?
    false
  end

  def perform; end

  def object?(object)
    @condition_object.attributes.instance_of?(object)
  end

  def screen?(screen)
    @result_object.payload['screen'] == screen
  end

  def selected
    @condition_object.attribute_object.selected
  end

  def selected_only
    @condition_object.attribute_object.selected_only
  end

  def saved
    @condition_object.attribute_object.saved
  end

  def saved_only
    @condition_object.attribute_object.saved_only
  end

  def current_user
    @result_object.user
  end

  def form_updater?
    @result_object.form_updater
  end

  # The validation of a save and the form updater of the apps request no assets.
  def assets?
    @result_object.assets != false
  end

  def last_changed_attribute
    @condition_object.payload['last_changed_attribute']
  end

  def params
    @condition_object.payload['params']
  end

  def result(backend, field, value = nil, skip_rerun: false)
    @result_object.run_backend_value(backend, field, value, skip_rerun: skip_rerun)
  end

  def change_flags(flags)
    @result_object.change_flags(flags)
  end
end
