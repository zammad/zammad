# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Whether another sender works depends on the provider that delivers the notifications.
class App.SettingsAreaItemNotificationSender extends App.SettingsAreaItem
  render: =>
    super

    return if App.Config.get('system_online_service')

    @ajax(
      id:   'notification_sender_hint'
      type: 'GET'
      url:  "#{@apiPath}/channels_email_notification"
      processData: true
      success: (data, status, xhr) =>
        App.Collection.loadAssets(data.assets)
        @renderHint(App.EmailNotificationSender.activeChannel(data))
    )

  renderHint: (channel) =>
    hint = App.EmailNotificationSender.hint(channel?.options.auth?.provider)
    return if !hint

    @$('.help-text').after($('<div class="alert alert--warning js-providerHint" role="alert"></div>').html(hint))
