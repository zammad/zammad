# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Issue6364SharingModeConditions, type: :db_migration do
  let(:unrelated_condition) { { 'ticket.state_id' => { 'operator' => 'is', 'value' => %w[1 2] } } }

  # Stored as given, bypassing the validations of the editors.
  def store(record, **attributes)
    record.tap { |r| r.update_columns(attributes) }
  end

  context 'with a condition keyed by attribute name' do
    let!(:overview) do
      store(create(:overview), condition: unrelated_condition.merge('organization.shared' => { 'operator' => 'is', 'value' => %w[true] }))
    end

    it 'renames the attribute and maps the value' do
      migrate

      expect(overview.reload.condition).to eq(unrelated_condition.merge('organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[everyone] }))
    end
  end

  context 'with a nested condition of the expert form' do
    let(:condition) do
      {
        'operator'   => 'AND',
        'conditions' => [
          { 'name' => 'ticket.state_id', 'operator' => 'is', 'value' => %w[1] },
          {
            'operator'   => 'OR',
            'conditions' => [
              { 'name' => 'organization.shared', 'operator' => 'is not', 'value' => 'false' },
            ],
          },
        ],
      }
    end
    let!(:trigger) { store(create(:trigger), condition: condition) }

    it 'renames the attribute and maps the value', :aggregate_failures do
      migrate

      nested = trigger.reload.condition['conditions'].second['conditions'].first
      expect(nested).to eq('name' => 'organization.sharing_mode', 'operator' => 'is not', 'value' => 'none')
      expect(trigger.condition['conditions'].first).to eq('name' => 'ticket.state_id', 'operator' => 'is', 'value' => %w[1])
    end
  end

  context 'with a boolean value' do
    let!(:sla) { store(create(:sla), condition: { 'organization.shared' => { 'operator' => 'is', 'value' => true } }) }

    it 'maps the value' do
      migrate

      expect(sla.reload.condition).to eq('organization.sharing_mode' => { 'operator' => 'is', 'value' => 'everyone' })
    end
  end

  context 'with a scheduler on organizations' do
    let!(:job) do
      store(create(:job, object: 'Organization', condition: { 'organization.name' => { 'operator' => 'contains', 'value' => 'Org' } }, perform: { 'organization.vip' => { 'value' => 'true' } }),
            condition: { 'organization.shared' => { 'operator' => 'is', 'value' => %w[false] } },
            perform:   { 'organization.shared' => { 'value' => 'true' } })
    end

    it 'migrates the condition and the attribute update', :aggregate_failures do
      migrate

      expect(job.reload.condition).to eq('organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[none] })
      expect(job.perform).to eq('organization.sharing_mode' => { 'value' => 'everyone' })
    end
  end

  context 'with a report profile' do
    let!(:profile) { store(create(:report_profile), condition: { 'organization.shared' => { 'operator' => 'is', 'value' => %w[true false] } }) }

    it 'maps every value' do
      migrate

      expect(profile.reload.condition).to eq('organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[everyone none] })
    end
  end

  context 'with a core workflow' do
    let!(:workflow) do
      store(create(:core_workflow, object: 'Organization'),
            condition_saved:    { 'organization.shared' => { 'operator' => 'is', 'value' => %w[true] } },
            condition_selected: { 'organization.shared' => { 'operator' => 'is', 'value' => %w[false] } },
            perform:            {
              'organization.shared' => { 'operator' => %w[select set_mandatory], 'select' => %w[false], 'set_mandatory' => 'true' },
              'organization.vip'    => { 'operator' => 'hide', 'hide' => 'true' },
            })
    end

    it 'migrates the conditions and the actions', :aggregate_failures do
      migrate

      workflow.reload
      expect(workflow.condition_saved).to eq('organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[everyone] })
      expect(workflow.condition_selected).to eq('organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[none] })
      expect(workflow.perform).to eq(
        'organization.sharing_mode' => { 'operator' => %w[select set_mandatory], 'select' => %w[none], 'set_mandatory' => 'true' },
        'organization.vip'          => { 'operator' => 'hide', 'hide' => 'true' },
      )
    end
  end

  context 'with a ticket workflow on the organization of the customer' do
    let!(:workflow) do
      store(create(:core_workflow, object: 'Ticket'),
            condition_selected: { 'customer.organization.shared' => { 'operator' => 'is', 'value' => %w[true] } },
            condition_saved:    {
              'operator'   => 'AND',
              'conditions' => [{ 'name' => 'customer.organization.shared', 'operator' => 'is not', 'value' => %w[false] }],
            })
    end

    it 'renames the attribute behind the customer and maps the value', :aggregate_failures do
      migrate

      workflow.reload
      expect(workflow.condition_selected).to eq('customer.organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[everyone] })
      expect(workflow.condition_saved['conditions']).to eq([{ 'name' => 'customer.organization.sharing_mode', 'operator' => 'is not', 'value' => %w[none] }])
    end
  end

  context 'with a value-less workflow action' do
    let!(:workflow) do
      store(create(:core_workflow, object: 'Organization'), perform: { 'organization.shared': { operator: 'hide', hide: 'true' } })
    end

    it 'renames the attribute only' do
      migrate

      expect(workflow.reload.perform).to eq('organization.sharing_mode' => { 'operator' => 'hide', 'hide' => 'true' })
    end
  end

  context 'with the selector settings' do
    before do
      %w[ticket_auto_assignment_selector time_accounting_selector ai_assistance_ticket_summary_selector].each do |name|
        Setting.set(name, { 'condition' => unrelated_condition.merge('organization.shared' => { 'operator' => 'is', 'value' => 'true' }) })
      end

      migrate
    end

    %w[ticket_auto_assignment_selector time_accounting_selector ai_assistance_ticket_summary_selector].each do |name|
      it "migrates #{name}" do
        expect(Setting.get(name)).to eq('condition' => unrelated_condition.merge('organization.sharing_mode' => { 'operator' => 'is', 'value' => 'everyone' }))
      end
    end
  end

  context 'with records that do not name the field' do
    let!(:overview) { store(create(:overview), condition: unrelated_condition, updated_at: 1.day.ago) }
    let!(:workflow) do
      store(create(:core_workflow, object: 'Organization'),
            condition_saved: { 'organization.shared_custom' => { 'operator' => 'is', 'value' => %w[true] } },
            updated_at:      1.day.ago)
    end

    it 'leaves them alone', :aggregate_failures do
      expect { migrate }
        .to not_change { overview.reload.attributes }
        .and not_change { workflow.reload.attributes }
    end
  end

  context 'with an unknown value' do
    let!(:overview) { store(create(:overview), condition: { 'organization.shared' => { 'operator' => 'is', 'value' => %w[maybe] } }) }

    it 'renames the attribute and keeps the value' do
      migrate

      expect(overview.reload.condition).to eq('organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[maybe] })
    end
  end

  context 'with conditions on a custom attribute of the same name' do
    let(:condition) do
      {
        'organization.sharing_mode'          => { 'operator' => 'is', 'value' => %w[Gold] },
        'customer.organization.sharing_mode' => { 'operator' => 'is not', 'value' => %w[Silver] },
        'organization.shared'                => { 'operator' => 'is', 'value' => %w[true] },
      }
    end
    let!(:trigger) { store(create(:trigger), condition: condition) }

    context 'when the upgrade moved the custom attribute aside' do
      before { create(:object_manager_attribute_text, object_name: 'Organization', name: '_sharing_mode') }

      it 'lets them follow it and gives the name to the mode', :aggregate_failures do
        migrate

        expect(trigger.reload.condition).to eq(
          'organization._sharing_mode'          => { 'operator' => 'is', 'value' => %w[Gold] },
          'customer.organization._sharing_mode' => { 'operator' => 'is not', 'value' => %w[Silver] },
          'organization.sharing_mode'           => { 'operator' => 'is', 'value' => %w[everyone] },
        )
      end
    end

    context 'when there was none to move aside' do
      let(:condition) { { 'organization.sharing_mode' => { 'operator' => 'is', 'value' => %w[everyone] } } }

      it 'leaves the name to the mode' do
        expect { migrate }.not_to change { trigger.reload.condition }
      end
    end
  end

  context 'with the ticket sharing pickers' do
    let(:workflows) { CoreWorkflow.where(name: 'base - admin organization sharing') }

    before { workflows.destroy_all }

    it 'adds their workflow' do
      expect { migrate }.to change { workflows.where(object: 'Organization', changeable: false).count }.from(0).to(1)
    end
  end
end
