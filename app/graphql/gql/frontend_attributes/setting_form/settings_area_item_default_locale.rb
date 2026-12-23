# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Gql::FrontendAttributes::SettingForm::SettingsAreaItemDefaultLocale < Gql::FrontendAttributes::SettingForm::Editor
  def attributes
    [
      frontend_attribute(
        name:        setting.name,
        display:     setting.title,
        data_type:   'select',
        data_option: { null: false, options: ::Locale.where(active: true).reorder(:name).to_h { [it.locale, it.name] } },
      ),
    ]
  end
end
