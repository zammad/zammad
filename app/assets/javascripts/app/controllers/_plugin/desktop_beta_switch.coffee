class App.DesktopBetaSwitch
  @isSwitchDismissed: ->
    App.LocalStorage.get('beta-ui-switch-dismiss')

  @isAvailableForUserRoles: ->
    role_ids = App.Config.get('ui_desktop_beta_switch_role_ids')

    return true if _.isEmpty(role_ids)

    user_role_ids = App.User.current().role_ids

    _.some(role_ids, (role_id) ->
      role_id = parseInt(role_id, 10)

      _.contains(user_role_ids, role_id) and App.Role.findNative(role_id)?.active is true
    )

  @isSwitchVisible: =>
    return false if not App.Config.get('ui_desktop_beta_switch')
    return false if not @isAvailableForUserRoles()
    return false if not App.User.current()?.permission('user_preferences.beta_ui_switch')
    return false if @isSwitchDismissed()

    true

  @isSwitchActive: ->
    App.Config.get('ui_desktop_beta_switch') and App.LocalStorage.get('beta-ui-switch')

  @dismissSwitch: ->
    App.LocalStorage.set('beta-ui-switch-dismiss', true)
    App.Event.trigger('ui:rerender')

    true

  @showSwitch: ->
    if App.LocalStorage.get('beta-ui-switch-dismiss')
      App.LocalStorage.delete('beta-ui-switch-dismiss')

    App.Event.trigger('ui:rerender')

    true

  @activateSwitch: ->
    App.LocalStorage.set('beta-ui-switch', true)

    true

  @navigateToDesktop: ->
    target = '/desktop'

    if window.location.hash
      target += "/#{window.location.hash}"

    window.location.href = target

  @autoRedirectToDesktop: =>
    # Automatically redirect to desktop view, if switch is active for the current user.
    @navigateToDesktop() if @isSwitchActive()

class App.DesktopBetaSwitchPlugin extends App.Controller
  constructor: ->
    super

    App.DesktopBetaSwitch.autoRedirectToDesktop()

App.Config.set('desktop_beta_switch', App.DesktopBetaSwitchPlugin, 'Plugins')
