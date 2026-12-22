class App.Organization extends App.Model
  @configure 'Organization', 'name', 'sharing_role_ids', 'sharing_member_ids', 'vip', 'note', 'active', 'updated_at'
  @extend Spine.Model.Ajax
  @url: @apiPath + '/organizations'
  @configure_attributes = [
    { name: 'name',           display: __('Name'),                tag: 'input',     type: 'text', limit: 100, null: false, info: true },
    # No object-manager attributes: Core Workflow shows the picker of the sharing mode and fills in its options.
    { name: 'sharing_role_ids',   display: __('Roles'), tag: 'organization_sharing_picker', candidates: 'sharing_role_options', multiple: true, null: true, translate: true, info: false, screen: { create: { shown: false }, edit: { shown: false } } },
    { name: 'sharing_member_ids', display: __('Select members for shared permissions'), tag: 'organization_sharing_picker', candidates: 'sharing_member_options', multiple: true, null: true, info: false, screen: { create: { shown: false }, edit: { shown: false } } },
    { name: 'created_by_id',  display: __('Created by'),    relation: 'User', readonly: 1, info: false },
    { name: 'created_at',     display: __('Created at'),    tag: 'datetime',  readonly: 1, info: false },
    { name: 'updated_by_id',  display: __('Updated by'),    relation: 'User', readonly: 1, info: false },
    { name: 'updated_at',     display: __('Updated at'),    tag: 'datetime',  readonly: 1, info: false },
  ]
  @configure_clone = true

  # Who may see the others' tickets is for admins of organizations: a placeholder prints the mode, never the selection.
  @replaceTagsWithheld = ['sharing_role_ids', 'sharing_member_ids', 'sharing_roles', 'sharing_members']

  @configure_overview = [
    'name',
    'sharing_mode',
  ]
  @configure_preview = [
    'name',
    'created_at',
  ]

  # The pickers follow the sharing mode, which comes with the attributes of the server.
  @updateAttributes: (attributes) ->
    super

    pickers = _.filter(@configure_attributes, (attribute) -> attribute.tag is 'organization_sharing_picker')
    others  = _.reject(@configure_attributes, (attribute) -> attribute.tag is 'organization_sharing_picker')
    mode    = _.findIndex(others, (attribute) -> attribute.name is 'sharing_mode')
    return if mode is -1

    others.splice(mode + 1, 0, pickers...)
    @configure_attributes = others

  @description = __('''
Using **organizations** you can **group** customers. This has two main benefits:

1. As an **agent** you don't just have an overview of the open tickets for one person but an **overview over their whole organization**.
2. As a **customer** you can also check the **tickets which your colleagues created** and modify their tickets (if the ticket sharing of the organization allows it, which can be defined per organization).
''')

  uiUrl: ->
    "#organization/profile/#{@id}"

  # A clone keeps the sharing mode only: it starts without members, to whom a selection could belong.
  prepareClone: ->
    @sharing_role_ids   = []
    @sharing_member_ids = []

  icon: ->
    'organization'

  # The selection itself is shown in the edit form only.
  viewPrintAttribute: (attributeName, attributes) ->
    return if attributeName isnt 'sharing_mode'

    selection = { per_role: @sharing_role_ids, per_member: @sharing_member_ids }[@sharing_mode]
    return if !selection

    "#{App.viewPrintItem(@sharing_mode, attributes[attributeName], undefined, false, @)} (#{selection.length})"

  members: (offset, limit, callback) ->
    member_ids         = @member_ids.slice(offset, limit)
    missing_member_ids = _.filter(member_ids, (id) -> !App.User.findNative(id))

    userResult = ->
      users = []
      for user_id in member_ids
        user = App.User.fullLocal(user_id)
        continue if !user
        users.push(user)
      return users

    return callback(userResult()) if missing_member_ids.length < 1

    App.Ajax.request(
      type: 'POST'
      url: "#{@constructor.apiPath}/users/search"
      data: JSON.stringify(
        query: '*'
        ids: missing_member_ids
        limit: limit
        full:  true
      )
      processData: true,
      success: (data, status, xhr) ->
        App.Collection.loadAssets(data.assets)
        callback(userResult())
      error: (data, status) ->
        callback([])
    )

  searchResultAttributes: ->
    classList = ['organization', 'organization-popover' ]
    icon = 'organization'

    if @active is false
      classList.push 'is-inactive'
      icon = 'inactive-' + icon

    display:    "#{@displayName()}"
    id:         @id
    class:      classList.join(' ')
    url:        @uiUrl()
    icon:       icon

  activityMessage: (item) ->
    return if !item
    return if !item.created_by

    if item.type is 'create'
      return App.i18n.translateContent('%s created organization |%s|', item.created_by.displayName(), item.title)
    else if item.type is 'update'
      return App.i18n.translateContent('%s updated organization |%s|', item.created_by.displayName(), item.title)
    return "Unknown action for (#{@objectDisplayName()}/#{item.type}), extend activityMessage() of model."

  isAccessibleBy: (requester, access) ->
    return true if requester.permission('admin')
    return true if requester.permission('ticket.agent')
    return false

  avatar: (size = 40, cssClass = '', popover = false) ->
    size = parseInt(size, 10)

    cssClass += ' ' if cssClass
    cssClass += "size-#{ size }"
    cssClass += ' organization-popover' if popover
    data      = " data-id=\"#{@id}\""

    return App.view('avatar_organization')
      active: @active
      cssClass: cssClass
      data: data
      vip: @vip
