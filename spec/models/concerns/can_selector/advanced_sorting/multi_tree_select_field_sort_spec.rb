# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe CanSelector::AdvancedSorting::MultiTreeSelectFieldSort, db_strategy: :reset do
  let(:attribute_params) { attributes_for(:object_manager_attribute_multi_tree_select) }
  let(:translate)        { true }

  let(:object_manager_attribute) do
    params = attribute_params
    params[:data_option][:translate] = translate

    attr = ObjectManager::Attribute.add(params)

    ObjectManager::Attribute.migration_execute(false)

    attr
  end

  let(:translated_order_de) do
    "'Change request','Service request','Service request::Consulting','Service request::New hardware','Service request::New software requirement','Incident','Incident::Hardware','Incident::Hardware::Keyboard','Incident::Hardware::Monitor','Incident::Hardware::Mouse','Incident::Softwareproblem','Incident::Softwareproblem::CRM','Incident::Softwareproblem::EDI','Incident::Softwareproblem::MS Office','Incident::Softwareproblem::MS Office::Excel','Incident::Softwareproblem::MS Office::Outlook','Incident::Softwareproblem::MS Office::PowerPoint','Incident::Softwareproblem::MS Office::Word','Incident::Softwareproblem::SAP','Incident::Softwareproblem::SAP::Authentication','Incident::Softwareproblem::SAP::Not reachable'"
  end

  let(:untranslated_order) do
    "'Change request','Incident','Incident::Hardware','Incident::Hardware::Keyboard','Incident::Hardware::Monitor','Incident::Hardware::Mouse','Incident::Softwareproblem','Incident::Softwareproblem::CRM','Incident::Softwareproblem::EDI','Incident::Softwareproblem::MS Office','Incident::Softwareproblem::MS Office::Excel','Incident::Softwareproblem::MS Office::Outlook','Incident::Softwareproblem::MS Office::PowerPoint','Incident::Softwareproblem::MS Office::Word','Incident::Softwareproblem::SAP','Incident::Softwareproblem::SAP::Authentication','Incident::Softwareproblem::SAP::Not reachable','Service request','Service request::Consulting','Service request::New hardware','Service request::New software requirement'"
  end

  describe '.applicable?' do
    context 'when attribute is a single tree select field' do
      let(:attribute_params) { attributes_for(:object_manager_attribute_tree_select) }

      it 'returns false' do
        expect(described_class).not_to be_applicable({ column: object_manager_attribute.name }, 'de-de', Ticket)
      end
    end

    context 'when attribute is a multi tree select field' do
      it 'returns true' do
        expect(described_class).to be_applicable({ column: object_manager_attribute.name }, 'de-de', Ticket)
      end

      context 'when translation is disabled' do
        let(:translate) { false }

        it 'returns true and can be instantiated', :aggregate_failures do
          expect(described_class).to be_applicable({ column: object_manager_attribute.name }, 'de-de', Ticket)

          expect { described_class.new({ column: object_manager_attribute.name }, 'de-de', Ticket) }.not_to raise_error
        end
      end
    end
  end

  describe '#calculate_sorting' do
    let(:input)    { { column: object_manager_attribute.name, direction: 'ASC' } }
    let(:instance) { described_class.new(input, locale, Ticket) }
    let(:result)   { instance.calculate_sorting }

    let(:column_reference) { "\"tickets\".\"#{object_manager_attribute.name}\"" }
    let(:meta_value_name)  { "\"_advanced_sorting_Ticket_#{object_manager_attribute.name}\"" }
    let(:order_reference)  { "#{meta_value_name} ASC" }

    context 'when locale is de-de' do
      let(:locale) { 'de-de' }

      it 'ranks a ticket by the positions of its values in the translated order' do
        expect(result).to eq(
          order:  order_reference,
          select: "NULLIF(ARRAY(SELECT position FROM (SELECT array_position(ARRAY[#{translated_order_de}]::text[], value::text) AS position FROM unnest(#{column_reference}) AS value) AS positions WHERE position IS NOT NULL ORDER BY position), '{}') as #{meta_value_name}",
        )
      end

      context 'when translation is disabled' do
        let(:translate) { false }

        it 'sorts by the untranslated path' do
          expect(result).to include(
            order:  order_reference,
            select: include(column_reference).and(include(untranslated_order)),
          )
        end
      end
    end

    context 'when the locale has no record' do
      let(:locale) { 'xx-xx' }

      it 'falls back to the order of the untranslated paths' do
        expect(result).to include(
          order:  order_reference,
          select: include(column_reference).and(include(untranslated_order)),
        )
      end
    end

    context 'when locale is en-us' do
      let(:locale) { 'en-us' }

      it 'returns correct result' do
        expect(result).to include(
          order:  order_reference,
          select: include(column_reference).and(include(untranslated_order)),
        )
      end
    end
  end
end
