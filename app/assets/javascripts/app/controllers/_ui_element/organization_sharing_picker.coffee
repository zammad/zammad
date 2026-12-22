# coffeelint: disable=camel_case_classes
# A ticket sharing picker of an organization. Its options are no object-manager attribute: Core Workflow
#   fills them into the hidden element named by `attribute.candidates`.
class App.UiElement.organization_sharing_picker extends App.UiElement.ApplicationUiElement
  @render: (attribute, params = {}) ->
    item        = $('<div>')
    candidates  = $('<div class="hide">').attr('data-name', attribute.candidates)
    picker      = @renderPicker(attribute, [], attribute.value)
    lastOptions = undefined

    # A redraw would reset a search the admin is typing.
    candidates.data('handleValue', (options) =>
      return if _.isEqual(options, lastOptions)

      selection   = if lastOptions is undefined then attribute.value else picker.find('.js-shadow').val()
      lastOptions = options

      newPicker = @renderPicker(attribute, @optionList(attribute, options), selection)
      picker.replaceWith(newPicker)
      picker = newPicker
    )

    item.append(candidates, picker)

  # The count follows the translated name, so that the name alone is looked up.
  @optionList: (attribute, options = []) ->
    list = for option in options
      name = if attribute.translate then App.i18n.translatePlain(option.name) else option.name

      { value: option.value, name: name, count: option.count, title: option.title }

    # The server sorts by the untranslated name.
    list = _.sortBy(list, (option) -> option.name.toLowerCase()) if attribute.translate

    for option in list
      { value: option.value, name: (if option.count? then "#{option.name} (#{option.count})" else option.name), title: option.title }

  @renderPicker: (attribute, options, value) ->
    config           = $.extend(true, {}, attribute)
    config.options   = options
    config.value     = value || []
    config.translate = false

    App.UiElement.column_select.render(config)
