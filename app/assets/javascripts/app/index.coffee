# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

#= require_self
#= require_tree ./lib/app_init
#= require_tree ./lib/mixins
#= require ./config
#= require_tree ./models
#= require_tree ./controllers/_application_controller
#= require_tree ./controllers
#= require_tree ./views
#= require_tree ./lib/app_post

class App extends Spine.Controller
  @viewPrint: (object, attributeName, attributes, table) ->
    if !attributes
      attributes = {}
      if object.constructor.attributesGet
        attributes = object.constructor.attributesGet()

    # The views of a single object may print a value with more than the attribute holds; a table keeps it plain.
    if !table
      printed = object.viewPrintAttribute?(attributeName, attributes)
      return printed if printed?
    attributeConfig = attributes[attributeName]
    value           = object[attributeName]
    valueRef        = undefined

    # check if relation is requested
    if !attributeConfig
      attributeNameNew = "#{attributeName}_id"
      attributeConfig   = attributes[attributeNameNew]
      if attributeConfig
        attributeName = attributeNameNew
        if object[attributeName]
          valueRef = value
          value    = object[attributeName]

    # in case of :: key, get the sub value
    if !value
      parts = attributeName.split('::')
      if parts[0] && parts[1] && object[ parts[0] ]
        value = object[ parts[0] ][ parts[1] ]

    # if we have no config, get output this way
    if !attributeConfig
      return @viewPrintItem(value)

    # check if valueRef already exists, no lookup needed later
    if !valueRef
      if attributeName.substr(attributeName.length-3, attributeName.length) is '_id'
        attributeNameWithoutRef = attributeName.substr(0, attributeName.length-3)
        if object[attributeNameWithoutRef]
          valueRef = object[attributeNameWithoutRef]

    @viewPrintItem(value, attributeConfig, valueRef, table, object)

  # define print name helper
  @viewPrintItem: (item, attributeConfig = {}, valueRef, table, object) ->

    # Show all "empty" values as a simple dash (-):
    #   - undefined
    #   - empty string
    #   - null
    #   - empty object ({})
    #   - empty array ([] or [''])
    return '-' if item is undefined
    return '-' if item is ''
    return '-' if item is null
    return '-' if typeof item isnt 'function' and _.isObject(item) and _.isEmpty(item)
    return '-' if _.isArray(item) and (_.isEmpty(item) or _.isEmpty(_.filter(item, (i) -> i isnt '')))
    result = ''
    items = [item]
    if _.isArray(item)
      items = item

    hasMoreItems = false
    if attributeConfig.display_limit
      if items.length > attributeConfig.display_limit
        hasMoreItems = true
      items = items.slice(0, attributeConfig.display_limit)

    sorted = if attributeConfig.tag is 'multiselect'
               if _.isArray(attributeConfig.options)
                 _.sortBy(items, (elem) -> _.findIndex(attributeConfig.options, (option) -> option.value == elem))
               else
                 _.sortBy(items, (elem) ->
                   displayValue = attributeConfig.options[elem]

                   if displayValue && attributeConfig.translate
                     displayValue = App.i18n.translatePlain(displayValue)

                   value = displayValue || elem

                   if typeof value is 'string'
                     value = value.toLocaleLowerCase()

                   value
                 )
             else
               items.sort()

    # lookup relation
    for item in sorted
      resultLocal = item
      if attributeConfig.relation || valueRef
        if valueRef
          item = valueRef
        else
          item = App[attributeConfig.relation].find(item)

      # check if parent structure
      if object?.constructor?.has_parents && attributeConfig.name is 'name'
        resultLocal = object.displayName()

      # if date is a object, get name of the object
      isObject = false
      if item && typeof item is 'object'
        isObject = true
        if item.displayNameLong
          resultLocal = item.displayNameLong()
        else if item.displayName
          resultLocal = item.displayName()
        else if not _.isUndefined(item.name)
          resultLocal = item.name
        else
          resultLocal = item.label

        if attributeConfig.translate
          resultLocal = App.i18n.translatePlain(resultLocal)

      # execute callback on content
      if attributeConfig.callback
        resultLocal = attributeConfig.callback(resultLocal, attributeConfig)

      # text2html in textarea view
      isHtmlEscape = false
      if attributeConfig.tag is 'textarea'
        isHtmlEscape = true
        resultLocal       = App.Utils.text2html(resultLocal)

      # remember, html snippets are already escaped
      else if attributeConfig.tag is 'richtext'
        isHtmlEscape = true

      # fillup options
      if !_.isEmpty(attributeConfig.options)
        if Array.isArray(attributeConfig.options)
          option = _.find(attributeConfig.options, (option) -> option.value == resultLocal)
          if option && option.name
            resultLocal = option.name
        else if attributeConfig.options[resultLocal]
          resultLocal = attributeConfig.options[resultLocal]

      # transform boolean
      if attributeConfig.tag is 'boolean'
        if resultLocal is true
          resultLocal = 'yes'
        else if resultLocal is false
          resultLocal = 'no'

      if attributeConfig.tag is 'active'
        resultLocal = _.findWhere(App.UiElement.active.OPTIONS, { value: resultLocal })?.name

      # translate content
      if attributeConfig.tag is 'active' || attributeConfig.translate || (isObject && item.translate && item.translate())
        isHtmlEscape = true
        resultLocal  = App.i18n.translateInline(resultLocal)

      # transform date
      if attributeConfig.tag is 'date'
        isHtmlEscape = true
        resultLocal = App.i18n.translateDate(resultLocal)

      linktemplate = @_placeholderReplacement(object, attributeConfig, resultLocal, isHtmlEscape)
      if linktemplate
        resultLocal = linktemplate
        isHtmlEscape = true

      # transform input tel|url to make it clickable
      if attributeConfig.tag is 'input' && !linktemplate
        if attributeConfig.type is 'tel'
          resultLocal = "<a href=\"#{App.Utils.phoneify(resultLocal)}\">#{App.Utils.htmlEscape(resultLocal)}</a>"
        else if attributeConfig.type is 'url' && !linktemplate
          resultLocal = App.Utils.linkify(resultLocal)
        else if !isHtmlEscape # escape only if it wasn't escaped previously
          resultLocal = App.Utils.htmlEscape(resultLocal)
        isHtmlEscape = true

      # use pretty time for datetime
      else if attributeConfig.tag is 'datetime'
        isHtmlEscape = true
        timestamp = App.i18n.translateTimestamp(resultLocal)

        buildTimeElementBase = ->
          title = timestamp
          timezone = ''
          if attributeConfig.include_timezone
            timezone_default = App.Config.get('timezone_default')
            title += " #{timezone_default}"
            timezone = " timezone=\"#{timezone_default}\""

          return {
            title: title,
            timezone: timezone
          }

        buildTimeElement = ->
          escalation = attributeConfig.class?.match?('escalation')
          humanTime = if !table then App.PrettyDate.humanTime(resultLocal, escalation) else ''
          timeBase = buildTimeElementBase()
          "<time class=\"humanTimeFromNow #{attributeConfig.class || ''}\" datetime=\"#{resultLocal}\" title=\"#{timeBase.title}\"#{timeBase.timezone}>#{humanTime}</time>"

        buildTimeElementWithContent = (content) ->
          timeBase = buildTimeElementBase()
          "<time class=\"#{attributeConfig.class || ''}\" datetime=\"#{resultLocal}\" title=\"#{timeBase.title}\"#{timeBase.timezone}>#{content}</time>"

        if attributeConfig.no_past_dates && resultLocal
          scheduledTime = new Date(resultLocal)
          currentTime = new Date()
          resultLocal = if scheduledTime < currentTime then buildTimeElementWithContent(__('due')) else buildTimeElement()
        else
          resultLocal = buildTimeElement()
      else if attributeConfig.tag is 'float'
        resultLocal = App.ViewHelpers.timeUnit(resultLocal)

      if !isHtmlEscape && typeof resultLocal is 'string'
        resultLocal = App.Utils.htmlEscape(resultLocal)

      if !_.isEmpty(result)
        result += ', '
      result += resultLocal

    if hasMoreItems
      result += ', …'

    result

  @_placeholderReplacement: (object, attributeConfig, resultLocal, isHtmlEscape) ->
    return if !object
    return if !attributeConfig
    return if _.isEmpty(attributeConfig.linktemplate)
    return if !object.constructor
    return if !object.constructor.className
    return if _.isEmpty(object[attributeConfig.name])
    placeholderObjects = { attribute: attributeConfig, session: App.Session.get(), config: App.Config.all() }
    placeholderObjects[object.constructor.className.toLowerCase()] = object

    value = resultLocal
    if !isHtmlEscape
      value = App.Utils.htmlEscape(value)

    "<a href=\"#{App.Utils.replaceTags(attributeConfig.linktemplate, placeholderObjects, true)}\" target=\"_blank\">#{value}</a>"

  @view: (name) ->
    template = (params = {}) ->
      JST["app/views/#{name}"](_.extend(params, App.ViewHelpers))
    template

class App.UiElement

window.App = App
