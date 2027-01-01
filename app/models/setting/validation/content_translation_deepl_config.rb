# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

class Setting::Validation::ContentTranslationDeepLConfig < Setting::Validation::ContentTranslationBackendConfig

  private

  def backend
    Service::ContentTranslation::Backend::DeepL
  end

end
