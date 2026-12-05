# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'models/core_workflow/base'

RSpec.describe 'CoreWorkflow > Action', type: :model do
  include_context 'with core workflow base'

  describe '.perform - Stop after match' do
    let(:stop_after_match) { false }

    before do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.priority_id': {
                 operator: 'hide',
                 hide:     'true'
               },
             })
      create(:core_workflow,
             object:           'Ticket',
             perform:          {
               'ticket.priority_id': {
                 operator: 'show',
                 show:     'true'
               },
             },
             stop_after_match: stop_after_match)
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.priority_id': {
                 operator: 'hide',
                 hide:     'true'
               },
             })
    end

    it 'does not stop' do
      expect(result[:visibility]['priority_id']).to eq('hide')
    end

    describe 'with stop_after_match' do
      let(:stop_after_match) { true }

      it 'does stop' do
        expect(result[:visibility]['priority_id']).to eq('show')
      end
    end
  end

  describe '.perform - Condition - Custom module' do
    let(:modules) { ['CoreWorkflow::Custom::Testa', 'CoreWorkflow::Custom::Testb', 'CoreWorkflow::Custom::Testc'] }
    let(:custom_class_false) do
      Class.new(CoreWorkflow::Custom::Backend) do
        def selected_attribute_match?
          false
        end
      end
    end
    let(:custom_class_true) do
      Class.new(CoreWorkflow::Custom::Backend) do
        def selected_attribute_match?
          true
        end
      end
    end
    let(:module_matches) { [] }
    let(:workflow) do
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'custom.module': {
                 operator: operator,
                 value:    modules,
               },
             })
    end

    before do
      module_matches.zip(modules).each do |module_match, module_path|
        stub_const module_path, module_match ? custom_class_true : custom_class_false
      end

      workflow
    end

    describe 'with "match all modules" false' do
      let(:operator)       { 'match all modules' }
      let(:module_matches) { [false, false, false] }

      it 'does not match' do
        expect(result[:matched_workflows]).not_to include(workflow.id)
      end
    end

    describe 'with "match all modules" true' do
      let(:operator)       { 'match all modules' }
      let(:module_matches) { [true, true, true] }

      it 'does match' do
        expect(result[:matched_workflows]).to include(workflow.id)
      end
    end

    describe 'with "match all modules" blank' do
      let(:modules)  { [] }
      let(:operator) { 'match all modules' }

      it 'does match' do
        expect(result[:matched_workflows]).to include(workflow.id)
      end
    end

    describe 'with "match one module" true' do
      let(:operator)       { 'match one module' }
      let(:module_matches) { [false, false, true] }

      it 'does match' do
        expect(result[:matched_workflows]).to include(workflow.id)
      end
    end

    describe 'with "match one module" false' do
      let(:operator)       { 'match one module' }
      let(:module_matches) { [false, false, false] }

      it 'does not match' do
        expect(result[:matched_workflows]).not_to include(workflow.id)
      end
    end

    describe 'with "match one module" blank' do
      let(:modules) { [] }
      let(:operator) { 'match one module' }

      it 'does match' do
        expect(result[:matched_workflows]).to include(workflow.id)
      end
    end

    describe 'with "match no modules" true' do
      let(:operator)       { 'match no modules' }
      let(:module_matches) { [false, false, false] }

      it 'does match' do
        expect(result[:matched_workflows]).to include(workflow.id)
      end
    end

    describe 'with "match no modules" false' do
      let(:operator)       { 'match no modules' }
      let(:module_matches) { [true, true, true] }

      it 'does not match' do
        expect(result[:matched_workflows]).not_to include(workflow.id)
      end
    end

    describe 'with "match no modules" blank' do
      let(:modules) { [] }
      let(:operator) { 'match no modules' }

      it 'does match' do
        expect(result[:matched_workflows]).to include(workflow.id)
      end
    end

    describe 'with an unregistered module' do
      let(:modules) { ['CoreWorkflow::Custom::Testa', 'UnregisteredModule'] }
      let(:module_matches) { [true] }
      let(:unregistered_class) do
        Class.new do
          def initialize(*); end

          def selected_attribute_match?
            true
          end
        end
      end
      let(:workflow) do
        build(:core_workflow,
              object:             'Ticket',
              condition_selected: {
                'custom.module': {
                  operator: operator,
                  value:    modules,
                },
              }).tap { |core_workflow| core_workflow.save!(validate: false) }
      end

      before do
        stub_const 'UnregisteredModule', unregistered_class
        allow(unregistered_class).to receive(:new)
      end

      describe 'with "match all modules"' do
        let(:operator) { 'match all modules' }

        it 'does not match and does not instantiate the module', :aggregate_failures do
          expect(result[:matched_workflows]).not_to include(workflow.id)
          expect(unregistered_class).not_to have_received(:new)
        end
      end

      describe 'with "match one module"' do
        let(:operator)       { 'match one module' }
        let(:module_matches) { [false] }

        it 'does not match and does not instantiate the module', :aggregate_failures do
          expect(result[:matched_workflows]).not_to include(workflow.id)
          expect(unregistered_class).not_to have_received(:new)
        end
      end

      describe 'with "match no modules"' do
        let(:operator)       { 'match no modules' }
        let(:module_matches) { [false] }

        it 'does match and does not instantiate the module', :aggregate_failures do
          expect(result[:matched_workflows]).to include(workflow.id)
          expect(unregistered_class).not_to have_received(:new)
        end
      end
    end
  end

  describe '.perform - Perform - Custom module' do
    let(:custom_class) do
      Class.new(CoreWorkflow::Custom::Backend) do
        def perform
          result('hide', 'priority_id')
        end
      end
    end
    let(:workflow) do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'custom.module': {
                 execute: ['CoreWorkflow::Custom::Testa'],
               },
             })
    end

    before do
      stub_const 'CoreWorkflow::Custom::Testa', custom_class
      workflow
    end

    it 'does perform the module' do
      expect(result[:visibility]['priority_id']).to eq('hide')
    end

    describe 'with an unregistered module' do
      let(:unregistered_class) do
        Class.new do
          def initialize(*); end

          def perform; end
        end
      end
      let(:workflow) do
        build(:core_workflow,
              object:  'Ticket',
              perform: {
                'custom.module': {
                  execute: ['UnregisteredModule'],
                },
              }).tap { |core_workflow| core_workflow.save!(validate: false) }
      end

      before do
        stub_const 'UnregisteredModule', unregistered_class
        allow(unregistered_class).to receive(:new)
      end

      it 'does not instantiate the module', :aggregate_failures do
        expect(result[:matched_workflows]).to include(workflow.id)
        expect(unregistered_class).not_to have_received(:new)
      end
    end
  end

  describe '.perform - Select' do
    let!(:workflow1) do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.group_id': {
                 operator: 'select',
                 select:   [ticket.group.id.to_s]
               },
             })
    end
    let!(:workflow2) do
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.group_id': {
                 operator: 'is',
                 value:    ticket.group.id.to_s
               },
             },
             perform:            {
               'ticket.owner_id': {
                 operator: 'select',
                 select:   [action_user.id.to_s]
               },
             })
    end

    it 'does match workflows' do
      expect(result[:matched_workflows]).to include(workflow1.id, workflow2.id)
    end

    it 'does select group' do
      expect(result[:select]['group_id']).to eq(ticket.group.id.to_s)
    end

    it 'does select owner (recursion)' do
      expect(result[:select]['owner_id']).to eq(action_user.id.to_s)
    end

    it 'does rerun 2 times (group select + owner select)' do
      expect(result[:rerun_count]).to eq(2)
    end
  end

  describe '.perform - Auto Select' do
    let!(:workflow1) do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.group_id': {
                 operator:    'auto_select',
                 auto_select: true
               },
             })
    end
    let!(:workflow2) do
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.group_id': {
                 operator: 'is',
                 value:    ticket.group.id.to_s
               },
             },
             perform:            {
               'ticket.owner_id': {
                 operator:    'auto_select',
                 auto_select: true
               },
             })
    end

    it 'does match workflows' do
      expect(result[:matched_workflows]).to include(workflow1.id, workflow2.id)
    end

    it 'does select group' do
      expect(result[:select]['group_id']).to eq(ticket.group.id.to_s)
    end

    it 'does select owner (recursion)' do
      expect(result[:select]['owner_id']).to eq(action_user.id.to_s)
    end

    it 'does rerun 2 times (group select + owner select)' do
      expect(result[:rerun_count]).to eq(2)
    end

    describe 'with owner' do
      let(:payload) do
        base_payload.merge('params' => {
                             'group_id' => ticket.group.id.to_s,
                             'owner_id' => action_user.id.to_s,
                           })
      end

      it 'does not select owner' do
        expect(result[:select]['owner_id']).to be_nil
      end

      it 'does rerun 0 times' do
        expect(result[:rerun_count]).to eq(0)
      end
    end
  end

  describe '.perform - Fill in' do
    let!(:workflow1) do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.group_id': {
                 operator: 'select',
                 select:   [ticket.group.id.to_s]
               },
             })
    end
    let!(:workflow2) do
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.group_id': {
                 operator: 'is',
                 value:    ticket.group.id.to_s
               },
             },
             perform:            {
               'ticket.title': {
                 operator: 'fill_in',
                 fill_in:  'hello'
               },
             })
    end

    it 'does match workflows' do
      expect(result[:matched_workflows]).to include(workflow1.id, workflow2.id)
    end

    it 'does select group' do
      expect(result[:select]['group_id']).to eq(ticket.group.id.to_s)
    end

    it 'does fill in title' do
      expect(result[:fill_in]['title']).to eq('hello')
    end

    it 'does rerun 1 time (group select + title fill in)' do
      expect(result[:rerun_count]).to eq(1)
    end
  end

  describe '.perform - Fill in empty' do
    let!(:workflow1) do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.group_id': {
                 operator: 'select',
                 select:   [ticket.group.id.to_s]
               },
             })
    end
    let!(:workflow2) do
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.group_id': {
                 operator: 'is',
                 value:    ticket.group.id.to_s
               },
             },
             perform:            {
               'ticket.title': {
                 operator:      'fill_in_empty',
                 fill_in_empty: 'hello'
               },
             })
    end

    it 'does match workflows' do
      expect(result[:matched_workflows]).to include(workflow1.id, workflow2.id)
    end

    it 'does select group' do
      expect(result[:select]['group_id']).to eq(ticket.group.id.to_s)
    end

    it 'does fill in title' do
      expect(result[:fill_in]['title']).to eq('hello')
    end

    it 'does rerun 1 time (group select + title fill in)' do
      expect(result[:rerun_count]).to eq(1)
    end

    describe 'with title' do
      let(:payload) do
        base_payload.merge('params' => {
                             'title' => 'ha!',
                           })
      end

      it 'does not fill in title' do
        expect(result[:fill_in]['title']).to be_nil
      end

      it 'does rerun 1 times (group select)' do
        expect(result[:rerun_count]).to eq(1)
      end
    end
  end

  describe '.perform - Rerun attributes default cache bug' do
    before do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.group_id': {
                 operator: 'select',
                 select:   [ticket.group.id.to_s]
               },
             })
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.group_id': {
                 operator: 'is_set',
               },
             },
             perform:            {
               'ticket.owner_id': {
                 operator: 'select',
                 select:   [action_user.id.to_s]
               },
             })
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.owner_id': {
                 operator: 'not_set',
               },
             },
             perform:            {
               'ticket.priority_id': {
                 operator: 'hide',
                 hide:     'true'
               },
             })
    end

    it 'does not hide priority id' do
      expect(result[:visibility]['priority_id']).to eq('show')
    end
  end

  describe '.perform - Clean up params after restrict values removed selected value by set_fixed_to' do
    let(:payload) do
      base_payload.merge('params' => {
                           'owner_id' => action_user.id,
                         })
    end

    before do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.group_id': {
                 operator: 'select',
                 select:   [ticket.group.id.to_s]
               },
             })
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.group_id': {
                 operator: 'is_set',
               },
             },
             perform:            {
               'ticket.owner_id': {
                 operator:     'set_fixed_to',
                 set_fixed_to: ['']
               },
             })
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.owner_id': {
                 operator: 'is_set',
               },
             },
             perform:            {
               'ticket.priority_id': {
                 operator: 'hide',
                 hide:     'true'
               },
             })
    end

    it 'does not allow owner_id' do
      expect(result[:restrict_values]['owner_id']).not_to include(action_user.id)
    end

    it 'does not hide priority id' do
      expect(result[:visibility]['priority_id']).to eq('show')
    end
  end

  describe '.perform - Clean up params after restrict values removed selected value by remove_option' do
    let(:payload) do
      base_payload.merge('params' => {
                           'owner_id' => action_user.id,
                         })
    end

    before do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.group_id': {
                 operator: 'select',
                 select:   [ticket.group.id.to_s]
               },
             })
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.group_id': {
                 operator: 'is_set',
               },
             },
             perform:            {
               'ticket.owner_id': {
                 operator:      'remove_option',
                 remove_option: [action_user.id]
               },
             })
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.owner_id': {
                 operator: 'is_set',
               },
             },
             perform:            {
               'ticket.priority_id': {
                 operator: 'hide',
                 hide:     'true'
               },
             })
    end

    it 'does not allow owner_id' do
      expect(result[:restrict_values]['owner_id']).not_to include(action_user.id)
    end

    it 'does not hide priority id' do
      expect(result[:visibility]['priority_id']).to eq('show')
    end
  end

  describe '.perform - Clean up params after restrict values removed selected value by default attributes' do
    let(:payload) do
      base_payload.merge('params' => {
                           'owner_id' => action_user.id,
                         })
    end

    before do
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.owner_id': {
                 operator: 'is_set',
               },
             },
             perform:            {
               'ticket.priority_id': {
                 operator: 'hide',
                 hide:     'true'
               },
             })
    end

    it 'does not allow owner_id' do
      expect(result[:restrict_values]['owner_id']).not_to include(action_user.id)
    end

    it 'does not hide priority id' do
      expect(result[:visibility]['priority_id']).to eq('show')
    end
  end

  describe '.perform - Default - auto selection based on only_shown_if_selectable' do
    it 'does auto select group' do
      expect(result[:select]['group_id']).not_to be_nil
    end

    it 'does auto hide group' do
      expect(result[:visibility]['group_id']).to eq('hide')
    end
  end

  describe '.perform - One field and two perform actions' do
    before do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.owner_id': {
                 operator:     %w[select set_optional],
                 select:       [action_user.id.to_s],
                 set_optional: 'true',
               },
             })
    end

    it 'does auto select owner' do
      expect(result[:select]['owner_id']).to eq(action_user.id.to_s)
    end

    it 'does set owner optional' do
      expect(result[:mandatory]['owner_id']).to be(false)
    end
  end

  describe '.perform - Hide mobile based on user login' do
    let(:base_payload) do
      {
        'event'      => 'core_workflow',
        'request_id' => 'default',
        'class_name' => 'User',
        'screen'     => 'create',
        'params'     => {
          'login' => 'nicole.special@zammad.org',
        },
      }
    end

    before do
      create(:core_workflow,
             object:             'User',
             condition_selected: { 'user.login'=>{ 'operator' => 'is', 'value' => 'nicole.special@zammad.org' } },
             perform:            { 'user.mobile'=>{ 'operator' => 'hide', 'hide' => 'true' } },)
    end

    it 'does hide mobile for user' do
      expect(result[:visibility]['mobile']).to eq('hide')
    end
  end

  describe '.perform - Readonly' do
    let!(:workflow1) do
      create(:core_workflow,
             object:  'Ticket',
             perform: {
               'ticket.group_id': {
                 operator:     'set_readonly',
                 set_readonly: 'true'
               },
             })
    end

    it 'does match workflow' do
      expect(result[:matched_workflows]).to include(workflow1.id)
    end

    it 'does set group readonly' do
      expect(result[:readonly]['group_id']).to be(true)
    end

    context 'when readonly unset' do
      let!(:workflow2) do
        create(:core_workflow,
               object:  'Ticket',
               perform: {
                 'ticket.group_id': {
                   operator:       'unset_readonly',
                   unset_readonly: 'true'
                 },
               })
      end

      it 'does match workflows' do
        expect(result[:matched_workflows]).to include(workflow1.id, workflow2.id)
      end

      it 'does set group readonly' do
        expect(result[:readonly]['group_id']).to be(false)
      end
    end
  end

  describe '.perform - Tree select add_option re-adds disabled defaults' do
    context 'with a tree_select attribute and add_option workflow', db_strategy: :reset do
      let(:field1_name) { SecureRandom.uuid }
      let(:field2_name) { SecureRandom.uuid }
      let(:options) do
        [
          {
            'name'     => 'Incident',
            'value'    => 'Incident',
            'children' => [
              {
                'disabled' => true,
                'value'    => 'Incident::Hardware',
                'children' => [
                  {
                    'name'  => 'Monitor',
                    'value' => 'Incident::Hardware::Monitor'
                  },
                  {
                    'name'     => 'Mouse',
                    'value'    => 'Incident::Hardware::Mouse',
                    'disabled' => true,
                  },
                  {
                    'name'  => 'Keyboard',
                    'value' => 'Incident::Hardware::Keyboard'
                  }
                ]
              },
            ]
          },
          {
            'name'  => 'Change request',
            'value' => 'Change request'
          }
        ]
      end
      let(:attribute_tree_select) do
        create(:object_manager_attribute_tree_select, data_option: {
                 'options' => options,
                 default: '',
               }, name: field1_name)
      end
      let(:attribute_multi_tree_select) do
        create(:object_manager_attribute_multi_tree_select, data_option: {
                 'options' => options,
                 default: '',
               }, name: field2_name)
      end

      before do
        attribute_tree_select
        attribute_multi_tree_select

        ObjectManager::Attribute.migration_execute

        create(:core_workflow,
               object:  'Ticket',
               perform: {
                 "ticket.#{field2_name}": {
                   operator:   'add_option',
                   add_option: ['Incident::Hardware::Mouse']
                 },
               })
      end

      it 'keeps one disabled and re-adds the other', aggregate_failures: true do
        field1_values = result[:restrict_values][field1_name]
        field2_values = result[:restrict_values][field2_name]

        expect(field1_values).not_to include('Incident::Hardware::Mouse', 'Incident::Hardware')
        expect(field2_values)
          .to include('Incident::Hardware::Mouse')
          .and not_include('Incident::Hardware')
      end
    end
  end

  describe '.perform - Option actions on a field missing from the screen' do
    let(:result) { CoreWorkflow.perform(payload: payload, user: ticket_customer) }

    {
      'auto_select' => [true,   []],
      'select'      => ['3',    []],
      'add_option'  => [['3'],  ['3']],
    }.each do |operator, (value, expected_values)|
      it "does not fail for #{operator}" do
        create(:core_workflow,
               object:  'Ticket',
               perform: {
                 'ticket.owner_id': {
                   'operator' => operator,
                   operator   => value
                 },
               })

        expect(result[:restrict_values]['owner_id'].to_a).to eq(expected_values)
      end
    end
  end

  describe '.perform - Saved value of a field missing from the params after option restriction' do
    let(:priority_low)                 { Ticket::Priority.find_by(name: '1 low') }
    let(:priority_normal)              { Ticket::Priority.find_by(name: '2 normal') }
    let(:priority_high)                { Ticket::Priority.find_by(name: '3 high') }
    let(:additional_ticket_attributes) { { priority: priority_high } }
    let(:payload) do
      base_payload.merge('screen' => 'edit', 'params' => { 'id' => ticket.id })
    end

    before do
      create(:core_workflow,
             object:             'Ticket',
             condition_selected: {
               'ticket.priority_id': {
                 operator: 'is',
                 value:    [priority_high.id.to_s],
               },
             },
             perform:            {
               'ticket.owner_id': {
                 operator: 'hide',
                 hide:     'true'
               },
             })
    end

    it 'matches the selected condition with the saved value' do
      expect(result[:visibility]['owner_id']).to eq('hide')
    end

    context 'with remove_option on the missing field' do
      before do
        create(:core_workflow,
               object:  'Ticket',
               perform: {
                 'ticket.priority_id': {
                   operator:      'remove_option',
                   remove_option: [priority_low.id.to_s]
                 },
               })
      end

      it 'matches the selected condition with the saved value' do
        expect(result[:visibility]['owner_id']).to eq('hide')
      end
    end

    context 'with set_fixed_to on the missing field' do
      before do
        create(:core_workflow,
               object:  'Ticket',
               perform: {
                 'ticket.priority_id': {
                   operator:     'set_fixed_to',
                   set_fixed_to: [priority_normal.id.to_s, priority_high.id.to_s]
                 },
               })
      end

      it 'matches the selected condition with the saved value' do
        expect(result[:visibility]['owner_id']).to eq('hide')
      end
    end

    context 'with a saved owner' do
      let(:owner)                        { create(:agent, groups: [group]) }
      let(:additional_ticket_attributes) { { owner: owner } }
      let(:payload) do
        base_payload.merge('screen' => 'edit', 'params' => { 'id' => ticket.id, 'group_id' => ticket.group_id.to_s })
      end

      before do
        create(:core_workflow,
               object:             'Ticket',
               condition_selected: {
                 'ticket.owner_id': {
                   operator: 'is',
                   value:    [owner.id.to_s],
                 },
               },
               perform:            {
                 'ticket.priority_id': {
                   operator: 'hide',
                   hide:     'true'
                 },
               })
      end

      it 'matches the selected condition with the saved owner' do
        expect(result[:visibility]['priority_id']).to eq('hide')
      end

      context 'with set_fixed_to on the missing owner field' do
        let(:owners) { create_list(:agent, 2, groups: [group]) }
        let(:owner)  { owners.last }

        before do
          create(:core_workflow,
                 object:  'Ticket',
                 perform: {
                   'ticket.owner_id': {
                     operator:     'set_fixed_to',
                     set_fixed_to: owners.map { |user| user.id.to_s }
                   },
                 })
        end

        it 'matches the selected condition with the saved owner' do
          expect(result[:visibility]['priority_id']).to eq('hide')
        end
      end
    end
  end
end
