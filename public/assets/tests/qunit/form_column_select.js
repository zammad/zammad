
// column_select
QUnit.test( "column_select check", assert => {
  $('#forms').append('<hr><h1>column_select check</h1><form id="form1"></form>')
  var el = $('#form1')
  var defaults = {
    column_select2: ['aaa', 'bbb'],
    column_select3: [1, '2'],
  }
  var options = {
    'aaa': 'aaa display',
    'bbb': 'bbb display',
    'ccc': 'ccc display',
    1: '1 display',
    '2': '2 display',
  }
  new App.ControllerForm({
    el: el,
    model: {
      configure_attributes: [
        { name: 'column_select1', display: 'ColumnSelect1', tag: 'column_select', options: options, null: true, default: defaults['column_select1'] },
        { name: 'column_select2', display: 'ColumnSelect2', tag: 'column_select', options: options, null: false, default: defaults['column_select2'] },
        { name: 'column_select3', display: 'ColumnSelect3', tag: 'column_select', options: options, null: false, default: defaults['column_select3'] },
      ]
    },
    autofocus: true
  })

  var params = App.ControllerForm.params(el)
  var test_params = {
    column_select1: [],
    column_select2: ['aaa', 'bbb'],
    column_select3: ['1', '2'],
  }
  assert.deepEqual(params, test_params, 'form param check')

  // add and remove selections
  $('[data-name="column_select1"] .js-pool .js-option[data-value="bbb"]').trigger('click')

  params = App.ControllerForm.params(el)
  test_params = {
    column_select1: ['bbb'],
    column_select2: ['aaa', 'bbb'],
    column_select3: ['1', '2'],
  }
  assert.deepEqual(params, test_params, 'form param check')

  var done = assert.async();
  setTimeout(function() {
    $('[data-name="column_select1"] .js-pool .js-option[data-value="aaa"]').trigger('click')
    $('[data-name="column_select2"] .js-pool .js-option[data-value="1"]').trigger('click')
    $('[data-name="column_select2"].js-selected .js-option[data-value="aaa"]').trigger('click')
    $('[data-name="column_select3"] .js-pool .js-option[data-value="aaa"]').trigger('click')

    params = App.ControllerForm.params(el)
    test_params = {
      column_select1: ['aaa', 'bbb'],
      column_select2: ['1', 'bbb'],
      column_select3: ['1', '2', 'aaa'],
    }
    assert.deepEqual(params, test_params, 'form param check')
    done();
  }, 400);

});

QUnit.test( "column_select search box", assert => {
  $('#forms').append('<hr><h1>column_select search box</h1><form id="form2"></form>')
  var el = $('#form2')
  var options = []
  for (var i = 1; i <= 11; i++) {
    options.push({ value: i, name: 'Option ' + (12 - i) })
  }

  new App.ControllerForm({
    el: el,
    model: {
      configure_attributes: [
        { name: 'column_select_few', display: 'ColumnSelectFew', tag: 'column_select', options: options.slice(0, 10), null: true },
        { name: 'column_select_many', display: 'ColumnSelectMany', tag: 'column_select', options: options, null: true },
      ]
    },
  })

  assert.equal(el.find('[data-attribute-name="column_select_few"] .js-search').length, 0, 'no search box up to ten options')
  assert.equal(el.find('[data-attribute-name="column_select_many"] .js-search').length, 1, 'search box from eleven options on')

  var pool = el.find('[data-attribute-name="column_select_many"] .js-pool .js-option')
  assert.deepEqual(pool.map(function() { return $(this).text() }).get().slice(0, 2), ['Option 11', 'Option 10'], 'keeps the order of an option list')

  el.find('[data-attribute-name="column_select_many"] .js-search').val('option 1').trigger('input')

  var shown = pool.not('.is-filtered').map(function() { return $(this).data('value') }).get()
  assert.deepEqual(shown, [1, 2, 11], 'filters the options by the search')
});
