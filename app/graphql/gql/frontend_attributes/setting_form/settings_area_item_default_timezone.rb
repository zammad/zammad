# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Gql::FrontendAttributes::SettingForm::SettingsAreaItemDefaultTimezone < Gql::FrontendAttributes::SettingForm::Editor
  def attributes
    [
      frontend_attribute(
        name:        setting.name,
        display:     setting.title,
        data_type:   'select',
        data_option: { null: false, options: TZInfo::Timezone.all_identifiers.index_with(&:itself) },
      ),
    ]
  end
end
