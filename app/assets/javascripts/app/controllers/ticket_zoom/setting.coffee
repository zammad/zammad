class App.TicketZoomSetting extends App.Controller
  events:
    'click .js-setting': 'openSettings'

  constructor: ->
    super
    return if !@permissionCheck('admin.ticket')
    @render()

  render: ->
    @html(App.view('ticket_zoom/setting')())

  openSettings: ->
    @navigate '#settings/ticket/articles'
