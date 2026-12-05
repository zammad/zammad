# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Setting::Validation::SsoLoginSource < Setting::Validation::Base
  def run
    return result_success if Auth::Sso::LoginSource.valid?(value)

    result_failed(format(__("'%s' is not a valid SSO login source."), value))
  end
end
