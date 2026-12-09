# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class App.EmailNotificationSender
  @activeChannel: (data) ->
    _.find(
      _.map(data.notification_channel_ids, (id) -> App.Channel.find(id))
      (channel) -> channel.active
    )

  @mailboxAddress: (channel) ->
    options = channel.options.outbound.options || {}
    options.shared_mailbox || options.user

  # The product name stays a reference, so the sender follows a later rename.
  @suggestion: (address) ->
    "\#{config.product_name} <#{address}>"

  # Each provider sends from another address only once the mailbox is allowed to.
  @hint: (provider) ->
    switch provider
      when 'google'
        App.i18n.translateContent(__('To send from another address than the address of this mailbox, add it as a send-as alias in Google first. Otherwise Google sends the notifications from the mailbox address.'))
      when 'microsoft365'
        App.i18n.translateContent(__('To send from another address than the address of this mailbox, give the mailbox the Send As permission for it in Microsoft 365 first. Otherwise Microsoft rejects the notifications.'))
      when 'microsoft365_hve'
        App.i18n.translateContent(__('Microsoft may reject notifications from another address than the address of the HVE account.'))
      when 'microsoft_graph'
        App.i18n.translateContent(__('Please note that email aliases have to be configured on the Microsoft 365 side beforehand. %l'), 'https://admin-docs.zammad.org/microsoft365-graph-account-aliases')

class App.ChannelEmailNotificationSender extends App.ControllerModal
  head: __('Notification Sender')
  buttonSubmit: true
  buttonCancel: true
  buttonClose: true
  shown: true

  content: =>
    @form = new App.ControllerForm(
      model:
        configure_attributes: [
          { name: 'notification_sender', display: __('Notification Sender'), tag: 'input', type: 'text', limit: 200, null: false, value: App.EmailNotificationSender.suggestion(App.EmailNotificationSender.mailboxAddress(@channel)) },
        ]
        className: ''
      autofocus: true
    )

    content = $('<div>').html(App.view('channel/email_notification_sender')(
      hint: App.EmailNotificationSender.hint(@channel.options.auth?.provider)
    ))
    content.find('.js-sender').append(@form.form)
    content

  onSubmit: (e) =>
    params = @formParam(e.target)

    errors = @form.validate(params)
    if errors
      @formValidate(form: e.target, errors: errors)
      return false

    @formDisable(e)

    # The page of a channel has not loaded the settings that App.Setting.set looks up.
    App.Setting.fetchFull(=>
      App.Setting.set('notification_sender', params.notification_sender,
        doneLocal: =>
          @close()
          @callback?()
        failLocal: =>
          @formEnable(e)
      )
    )
