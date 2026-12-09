# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class App.ChannelNotificationConnect extends App.ControllerModal
  buttonCancel: true
  buttonClose: true
  sharedMailbox: false

  content: =>
    content = $('<div>').html(App.view(@view)())
    return content if !@sharedMailbox

    sharedMailbox = @channel?.options.outbound.options?.shared_mailbox

    @form = new App.ControllerForm(
      model:
        configure_attributes: [
          { name: 'mailbox_type',   display: __('Mailbox type'),   tag: 'select', options: { user: __('User mailbox'), shared: __('Shared mailbox') }, translate: true, null: false, value: if sharedMailbox then 'shared' else 'user' },
          { name: 'shared_mailbox', display: __('Shared mailbox'), tag: 'input', type: 'email', limit: 120, null: !sharedMailbox, placeholder: __('user@your-organization.tld'), hide: !sharedMailbox, value: sharedMailbox },
        ]
        className: ''
      handlers: [
        App.FormHandlerChannelAccountMailboxType.run
      ]
    )

    content.find('.js-mailbox').append(@form.form)
    content

  onSubmit: (e) =>
    signInUrl = @signInUrl

    if @sharedMailbox
      params = @formParam(e.target)

      errors = @form.validate(params)
      if errors
        @formValidate(form: e.target, errors: errors)
        return false

      @formDisable(e)

      if params.mailbox_type is 'shared' and params.shared_mailbox
        signInUrl += "&shared_mailbox=#{encodeURIComponent(params.shared_mailbox)}"

    window.location.href = signInUrl
