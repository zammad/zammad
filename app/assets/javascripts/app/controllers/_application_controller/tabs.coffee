class App.ControllerTabs extends App.Controller
  events:
    'click .nav-tabs [data-toggle="tab"]': 'tabRemember'

  constructor: (params) ->
    @originParams = params # remember params for sub-controller
    super(params)

    # check authentication
    if @constructor.requiredPermission
      if !@permissionCheckRedirect(@constructor.requiredPermission)
        throw "No permission for #{@constructor.requiredPermission}"

  show: (params = {}) =>
    if routedTab = @routedTabLink(params.tab)
      routedTab.tab('show')

      # A page rebuilt without a tab in its params, e.g. on 'ui:rerender', falls back to this one.
      @Config.set('lastTab', routedTab.attr('href'))
    else
      @replaceRouteWithActiveTab()

    return if !@controllerList
    for localeController in @controllerList
      if localeController && localeController.show
        localeController.show()

  hide: =>
    return if !@controllerList
    for localeController in @controllerList
      if localeController && localeController.hide
        localeController.hide()

  render: ->
    displayTabs = []

    # Filter out tabs which use custom controllers that the current user has no permission to access (#5328).
    _.each(@tabs, (tab) =>
      displayTabs.push(tab) if not tab.controller
      return if tab.controller.requiredPermission and !@permissionCheck(tab.controller.requiredPermission)
      displayTabs.push(tab)
    )

    @html App.view('generic/tabs')(
      header: @header
      description: @description
      subHeader: @subHeader
      tabs: displayTabs
      addTab: @addTab
      headerSwitchName: @headerSwitchName
      headerSwitchChecked: @headerSwitchChecked
      alert: @alert
    )

    # insert content
    for tab in displayTabs
      @$('.tab-content').append("<div class=\"tab-pane\" id=\"#{tab.target}\"></div>")
      if tab.controller
        params = tab.params || {}
        params.name = tab.name
        params.target = tab.target
        params.el = @$("##{tab.target}")
        @controllerList ||= []
        @controllerList.push new tab.controller(_.extend({}, @originParams, params))

    # check if tabs need to be show / cant' use .tab(), because tabs are note shown (only one tab exists)
    if displayTabs.length <= 1
      @$('.tab-pane').addClass('active')
      return

    # set routed, last or first tab to active
    @lastActiveTab = @Config.get('lastTab')
    if routedTab = @routedTabLink(@originParams?.tab)
      routedTab.tab('show')
    else if @lastActiveTab &&  @$(".nav-tabs li a[href='#{@lastActiveTab}']")[0]
      @$(".nav-tabs li a[href='#{@lastActiveTab}']").tab('show')
    else
      @$('.nav-tabs li:first a').tab('show')

    # Bootstrap looks the pane up in the document, which misses it while a hidden task
    #   is detached from it, e.g. an admin page rendered anew after a setting change.
    @$(@$('.nav-tabs li.active a').attr('href')).addClass('active')

  tabRemember: (e) =>
    @lastActiveTab = $(e.target).attr('href')
    @Config.set('lastTab', @lastActiveTab)
    @navigate("#{@tabsRoute}/#{@lastActiveTab.replace(/^#/, '')}") if @tabsRoute

  # The tab comes from the URL, so it is compared instead of being put into a selector.
  routedTabLink: (target) =>
    return if !@tabsRoute || !target
    link = @$('.nav-tabs [data-toggle="tab"]').filter(-> $(@).attr('href') is "##{target}")
    return if !link.length
    link

  # Without the shown tab in the URL, going back from the next tab would not switch back to it.
  #   'Spine.Route' hears of a hash change through its event only, so its path is corrected too.
  replaceRouteWithActiveTab: =>
    return if !@tabsRoute || !window.history
    target = @$('.nav-tabs li.active [data-toggle="tab"]').attr('href')
    return if !target
    url = "#{@tabsRoute}/#{target.replace(/^#/, '')}"
    window.history.replaceState(null, null, url)
    Spine.Route.path = url.replace(/^#/, '')
