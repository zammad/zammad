class App.SettingsAreaSwitchSso extends App.SettingsAreaSwitch
  constructor: ->
    super
    @subscribeId = App.Setting.subscribe(@toggleTrustedIpsWarning, clear: false)

  release: =>
    App.Setting.unsubscribe(@subscribeId)

  render: =>
    @subSettings = (App.Setting.findByAttribute('name', name) for name in @setting.preferences.sub)

    # A single form for all sub-settings, so they share one submit button.
    @html App.view('settings/switch')(
      checked:    App.Setting.get(@setting.name)
      setting:    @setting
      subSetting: [@setting]
    )

    params = {}
    params[subSetting.name] = subSetting.state_current.value for subSetting in @subSettings

    new App.ControllerForm(
      el:        @$('.form-item')
      params:    params
      model:     { configure_attributes: _.flatten((subSetting.options.form for subSetting in @subSettings), true), className: '' }
      autofocus: false
    )

    @$('.page-content > .help-text').after(App.view('settings/sso_trusted_ips_warning')())
    @toggleTrustedIpsWarning()

  # One submit saves all sub-settings, each of which holds a single form field named like the setting.
  update: (e) =>
    e.preventDefault()
    @formDisable(e)
    @saveSubSettings(e, @formParam(e.target), @subSettings.slice())

  saveSubSettings: (e, params, pending) =>
    if _.isEmpty(pending)
      @formEnable(e)
      App.Event.trigger 'notify', {
        type:    'success'
        msg:     __('Update successful.')
        timeout: 2000
      }
      return

    subSetting = pending.shift()
    App.Setting.set(subSetting.name, params[subSetting.name],
      done: =>
        App.Setting.preferencesPost(subSetting)
        @saveSubSettings(e, params, pending)

      # App.Setting.set restores the previous value without notifying subscribers, so the warning has to follow it here.
      fail: (settings, details) =>
        @toggleTrustedIpsWarning()
        @formEnable(e)
        App.Event.trigger 'notify', {
          type:    'error'
          msg:     details.error_human || details.error || __('The object could not be updated.')
          timeout: 3000
        }
    )

  toggleTrustedIpsWarning: =>
    @$('.js-trustedIpsWarning').toggleClass('hide', !@trustedIpsWarningNeeded())

  trustedIpsWarningNeeded: ->
    return false if !@settingValue(@setting.name)

    trustedIps = @settingValue('auth_sso_trusted_ips')
    _.isEmpty(trustedIps?.toString().trim())

  settingValue: (name) ->
    App.Setting.findByAttribute('name', name)?.state_current?.value
