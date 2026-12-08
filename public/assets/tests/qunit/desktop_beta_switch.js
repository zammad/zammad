// Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

window.onload = function() {
  var setRoles = function(active) {
    App.Role.refresh([
      { name: 'Agent',    permission_ids: [50], active: true,   id: 2 },
      { name: 'Beta',     permission_ids: [],   active: active, id: 4 },
      { name: 'Customer', permission_ids: [50], active: true,   id: 3 },
    ])
  }

  App.Permission.refresh([
    { name: 'user_preferences.beta_ui_switch', active: true, id: 50 },
  ])

  App.User.refresh([
    { login: 'john.doe@example.com', firstname: 'John', lastname: 'Doe', email: 'john.doe@example.com', role_ids: [2, 4], active: true, id: 6 },
  ])

  App.Session.set(6)
  App.Config.set('ui_desktop_beta_switch', true)

  QUnit.test('switch is offered to every role without a role restriction', assert => {
    setRoles(false)
    App.Config.set('ui_desktop_beta_switch_role_ids', [])

    assert.true(App.DesktopBetaSwitch.isAvailableForUserRoles())
    assert.true(App.DesktopBetaSwitch.isSwitchVisible())
  })

  QUnit.test('switch is offered for an active configured role of the user', assert => {
    setRoles(true)
    App.Config.set('ui_desktop_beta_switch_role_ids', ['4'])

    assert.true(App.DesktopBetaSwitch.isAvailableForUserRoles())
    assert.true(App.DesktopBetaSwitch.isSwitchVisible())
  })

  QUnit.test('switch is not offered for a deactivated configured role of the user', assert => {
    setRoles(false)
    App.Config.set('ui_desktop_beta_switch_role_ids', ['4'])

    assert.false(App.DesktopBetaSwitch.isAvailableForUserRoles())
    assert.false(App.DesktopBetaSwitch.isSwitchVisible())
  })

  QUnit.test('switch is not offered for a configured role the user does not have', assert => {
    setRoles(true)
    App.Config.set('ui_desktop_beta_switch_role_ids', ['3'])

    assert.false(App.DesktopBetaSwitch.isAvailableForUserRoles())
    assert.false(App.DesktopBetaSwitch.isSwitchVisible())
  })
}
