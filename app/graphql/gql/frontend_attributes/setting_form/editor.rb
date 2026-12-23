# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# A custom editor of the legacy settings page (`preferences[:controller]`), described as frontend attributes.
class Gql::FrontendAttributes::SettingForm::Editor
  include Gql::Concerns::BuildsFrontendAttributes

  attr_reader :setting

  def initialize(setting)
    @setting = setting
  end

  def attributes
    raise NotImplementedError
  end
end
