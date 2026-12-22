QUnit.test('organization_sharing_picker', assert => {
  $('#forms').append('<hr><h1>organization_sharing_picker</h1><form id="form1"></form>')
  var el = $('#form1')

  new App.ControllerForm({
    el: el,
    model: {
      configure_attributes: [
        { name: 'sharing_role_ids', display: 'Roles', tag: 'organization_sharing_picker', candidates: 'sharing_role_options', multiple: true, null: true, translate: true },
        { name: 'sharing_member_ids', display: 'Members', tag: 'organization_sharing_picker', candidates: 'sharing_member_options', multiple: true, null: true },
      ]
    },
    params: { sharing_role_ids: [2], sharing_member_ids: [] },
  })

  assert.deepEqual(App.ControllerForm.params(el), { sharing_role_ids: [], sharing_member_ids: [] }, 'renders without options until they are filled in')

  el.find('[data-name="sharing_role_options"]').data('handleValue')([
    { value: 1, name: 'Customer', count: 1337 },
    { value: 2, name: 'Team lead', count: 2 },
  ])

  var roles = el.find('[data-attribute-name="sharing_role_ids"] .js-pool .js-option').map(function() { return $(this).text() }).get()
  assert.deepEqual(roles, ['Customer (1337)', 'Team lead (2)'], 'appends the member count to the role name')
  assert.deepEqual(App.ControllerForm.params(el).sharing_role_ids, ['2'], 'selects the saved roles')

  el.find('[data-attribute-name="sharing_role_ids"] .js-pool .js-option[data-value="1"]').trigger('click')
  el.find('[data-name="sharing_role_options"]').data('handleValue')([
    { value: 1, name: 'Customer', count: 1338 },
    { value: 2, name: 'Team lead', count: 2 },
  ])

  assert.deepEqual(App.ControllerForm.params(el).sharing_role_ids, ['1', '2'], 'keeps the current selection when the options change')

  el.find('[data-name="sharing_member_options"]').data('handleValue')([
    { value: 3, name: 'Nicole Braun', title: 'nicole.braun@zammad.org' },
  ])

  var member = el.find('[data-attribute-name="sharing_member_ids"] .js-pool .js-option')
  assert.equal(member.text(), 'Nicole Braun', 'prints the member name without a count')
  assert.equal(member.attr('title'), 'nicole.braun@zammad.org', 'shows the email on hover')
});

QUnit.test('organization_sharing_picker keeps a search and orders by the translated name', assert => {
  $('#forms').append('<hr><h1>organization_sharing_picker search</h1><form id="form2"></form>')
  var el = $('#form2')

  new App.ControllerForm({
    el: el,
    model: {
      configure_attributes: [
        { name: 'sharing_role_ids', display: 'Roles', tag: 'organization_sharing_picker', candidates: 'sharing_role_options', multiple: true, null: true, translate: true },
      ]
    },
  })

  var options = [{ value: 2, name: 'team lead', count: 2 }, { value: 1, name: 'Customer', count: 1 }]
  for (var i = 3; i <= 11; i++) {
    options.push({ value: i, name: 'Role ' + i, count: 0 })
  }
  var handleValue = el.find('[data-name="sharing_role_options"]').data('handleValue')

  handleValue(options)

  var roles = el.find('.js-pool .js-option').map(function() { return $(this).text() }).get()
  assert.deepEqual([roles[0], roles[roles.length - 1]], ['Customer (1)', 'team lead (2)'], 'orders the roles by their translated name')

  el.find('.js-search').val('team')
  handleValue($.extend(true, [], options))

  assert.equal(el.find('.js-search').val(), 'team', 'keeps the search when the options did not change')
});

QUnit.test('App.Organization places the sharing pickers after the sharing mode', assert => {
  var attributes = [
    { name: 'name', object: 'Organization', display: 'Name', data_type: 'input', data_option: { type: 'text' }, screens: {} },
    { name: 'sharing_mode', object: 'Organization', display: 'Ticket sharing', data_type: 'select', data_option: { options: {} }, screens: {} },
    { name: 'domain', object: 'Organization', display: 'Domain', data_type: 'input', data_option: { type: 'text' }, screens: {} },
  ]

  var pickersFollowMode = function() {
    var names = _.pluck(App.Organization.configure_attributes, 'name')
    var mode  = names.indexOf('sharing_mode')

    return mode > -1 && names[mode + 1] === 'sharing_role_ids' && names[mode + 2] === 'sharing_member_ids'
  }

  App.Organization.updateAttributes(attributes)
  assert.ok(pickersFollowMode(), 'after the first update')

  App.Organization.updateAttributes(attributes)
  assert.ok(pickersFollowMode(), 'after a repeated update')

  App.Organization.resetAttributes()
  App.Organization.updateAttributes(attributes)
  assert.ok(pickersFollowMode(), 'after a reset')

  App.Organization.resetAttributes()
});
