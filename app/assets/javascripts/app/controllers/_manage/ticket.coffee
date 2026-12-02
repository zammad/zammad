class Ticket extends App.ControllerTabs
  @requiredPermission: 'admin.ticket'
  header: __('Ticket')
  tabsRoute: '#settings/ticket'
  constructor: ->
    super

    @title('Ticket', true)
    @tabs = [
      { name: __('Base'),                target: 'base',                controller: App.SettingsArea, params: { area: 'Ticket::Base' } }
      { name: __('Number'),              target: 'number',              controller: App.SettingsArea, params: { area: 'Ticket::Number' } }
      { name: __('Auto Assignment'),     target: 'auto_assignment',     controller: App.SettingTicketAutoAssignment }
      { name: __('Notifications'),       target: 'notification',        controller: App.SettingTicketNotifications }
      { name: __('Duplicate Detection'), target: 'duplicate_detection', controller: App.SettingTicketDuplicateDetection }
      { name: __('Articles'),            target: 'articles',            controller: App.SettingsArea, params: { area: 'Ticket::Articles' } }
    ]
    @render()

App.Config.set('SettingTicket', { prio: 1700, parent: '#settings', name: __('Ticket'), target: '#settings/ticket', controller: Ticket, permission: ['admin.ticket'] }, 'NavBarAdmin')
