# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class AuthThirdPartyAutoLinkDescription < ActiveRecord::Migration[8.1]
  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    Setting.find_by(name: 'auth_third_party_auto_link_at_inital_login')&.update!(
      description: 'Enables the automatic linking of an existing account on initial login via a third party application. If this is disabled, an existing user must first log into Zammad and then link his "Third Party" account to his Zammad account via Profile -> Linked Accounts. The email address sent by the identity provider is trusted as is, so only enable this if all configured identity providers verify email addresses.',
    )
  end
end
