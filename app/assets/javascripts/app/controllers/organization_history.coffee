class App.OrganizationHistory extends App.GenericHistory
  # The ticket sharing selections are no attributes of the model, so their names are not looked up.
  translateItemAttribute: (item) ->
    label = { sharing_roles: __('Shared with roles'), sharing_members: __('Shared with members') }[item.attribute]
    return @T(label) if label

    super(item)

  fetch: =>
    @ajax(
      id:    'organization_history'
      type:  'GET'
      url:   "#{@apiPath}/organizations/history/#{@organization_id}"
      success: (data, status, xhr) =>
        App.Collection.loadAssets(data.assets)
        @items = data.history
        @render()
    )
