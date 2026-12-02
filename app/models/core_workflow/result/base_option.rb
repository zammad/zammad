# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class CoreWorkflow::Result::BaseOption < CoreWorkflow::Result::Backend
  def remove_excluded_param_values
    return if saved_value_selected?

    if multiple?
      remove_array
    elsif excluded_by_restrict_values?(@result_object.payload['params'][field])
      remove_string
    end
  end

  def skip?
    @result_object.payload['params'][field].blank?
  end

  # a field missing from the params (e.g. removed from the form) is selected with its saved value
  def saved_value_selected?
    return false if @result_object.payload['params'].key?(field)

    values = Array.wrap(@result_object.attributes.saved_only&.try(field)).map(&:to_s)
    values.any?(&:present?) && values.none? { |value| excluded_by_restrict_values?(value) }
  end

  def remove_array
    @result_object.payload['params'][field] = Array.wrap(@result_object.payload['params'][field]).reject do |v|
      excluded = excluded_by_restrict_values?(v)
      if excluded
        set_rerun
      end
      excluded
    end
  end

  def first_value_default
    restrict_values.first
  end

  def relation_value_default
    return if !@result_object.payload['screen'].starts_with?('create')
    return if attribute.blank?
    return if !@result_object.attributes.attribute_options_relation?(attribute)

    value = @result_object.attributes.options_relation_default(attribute)
    return if excluded_by_restrict_values?(value)

    value
  end

  def init_value_default
    return if !@result_object.payload['screen'].starts_with?('create')

    new_only = @result_object.attributes.new_only
    return if !new_only&.has_attribute?(field)

    value = new_only[field]
    return if excluded_by_restrict_values?(value)

    value
  end

  def remove_string
    @result_object.payload['params'][field] = relation_value_default || init_value_default || first_value_default
    set_rerun
  end

  def excluded_by_restrict_values?(value)
    restrict_values.exclude?(value.to_s)
  end

  def readd_excluded_param_values
    if multiple?
      restore_array
    else
      restore_string
    end
  end

  def new_value_rerun(field, new_value)
    return if new_value == @result_object.payload['params'][field]

    set_rerun
  end

  def restore_array
    new_value = Array.wrap(@result_object.payload_backup['params'][field]).map(&:to_s) & restrict_values

    new_value_rerun(field, new_value)

    @result_object.payload['params'][field] = new_value
  end

  def restore_string
    new_value = @result_object.payload_backup['params'][field]
    return if excluded_by_restrict_values?(new_value)

    new_value_rerun(field, new_value)

    @result_object.payload['params'][field] = new_value
  end
end
