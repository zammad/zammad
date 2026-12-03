# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe CanSelector::AdvancedSorting::MultiSelectFieldSort, db_strategy: :reset do
  let(:attribute_params) { attributes_for(:object_manager_attribute_multiselect) }
  let(:translate)        { true }
  let(:custom_sort)      { false }

  let(:object_manager_attribute) do
    params = attribute_params
    params[:data_option][:translate] = translate
    params[:data_option][:options]   = {
      '1' => 'Role',
      '2' => 'User',
      '3' => 'Group',
    }

    if custom_sort
      params[:data_option][:customsort] = 'on'
      params[:data_option][:options] = [
        {
          'name'  => 'User',
          'value' => '2',
        },
        {
          'name'  => 'Role',
          'value' => '1',
        },
        {
          'name'  => 'Group',
          'value' => '3',
        },
      ]
    end

    attr = ObjectManager::Attribute.add(params)

    ObjectManager::Attribute.migration_execute(false)

    attr
  end

  describe '.applicable?' do
    context 'when attribute is a single select field' do
      let(:attribute_params) { attributes_for(:object_manager_attribute_select) }

      it 'returns false' do
        expect(described_class).not_to be_applicable({ column: object_manager_attribute.name }, 'de-de', Ticket)
      end
    end

    context 'when attribute is a multiselect field' do
      it 'returns true' do
        expect(described_class).to be_applicable({ column: object_manager_attribute.name }, 'de-de', Ticket)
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

    context 'when translate is true' do
      let(:translate) { true }

      context 'when locale is de-de' do
        let(:locale) { 'de-de' }

        it 'ranks a ticket by the positions of its values in the German order (Benutzer, Gruppe, Rolle)' do
          expect(result).to eq(
            order:  order_reference,
            select: "NULLIF(ARRAY(SELECT position FROM (SELECT array_position(ARRAY['2','3','1']::text[], value::text) AS position FROM unnest(#{column_reference}) AS value) AS positions WHERE position IS NOT NULL ORDER BY position), '{}') as #{meta_value_name}",
          )
        end
      end

      context 'when locale is en-us' do
        let(:locale) { 'en-us' }

        it 'sorts by the English names (Group, Role, User)' do
          expect(result).to include(
            order:  order_reference,
            select: include(column_reference).and(include("'3','1','2'")),
          )
        end
      end
    end

    context 'when translate is false' do
      let(:translate) { false }

      context 'when locale is de-de' do
        let(:locale) { 'de-de' }

        it 'sorts by the untranslated names (Group, Role, User)' do
          expect(result).to include(
            order:  order_reference,
            select: include(column_reference).and(include("'3','1','2'")),
          )
        end
      end

      context 'when locale is en-us' do
        let(:locale) { 'en-us' }

        it 'sorts by the English names (Group, Role, User)' do
          expect(result).to include(
            order:  order_reference,
            select: include(column_reference).and(include("'3','1','2'")),
          )
        end
      end
    end

    context 'when the locale has no record' do
      let(:locale) { 'xx-xx' }

      it 'falls back to the order of the untranslated names' do
        expect(result).to include(
          order:  order_reference,
          select: include(column_reference).and(include("'3','1','2'")),
        )
      end
    end

    context 'when custom sort is set' do
      let(:custom_sort) { true }

      shared_examples 'correct result (custom sort)' do
        it 'keeps the order of the options (User, Role, Group)' do
          expect(result).to include(
            order:  order_reference,
            select: include(column_reference).and(include("'2','1','3'")),
          )
        end
      end

      context 'when translate is true' do
        let(:translate) { true }

        context 'when locale is de-de' do
          let(:locale) { 'de-de' }

          it_behaves_like 'correct result (custom sort)'
        end

        context 'when locale is en-us' do
          let(:locale) { 'en-us' }

          it_behaves_like 'correct result (custom sort)'
        end
      end

      context 'when translate is false' do
        let(:translate) { false }

        context 'when locale is de-de' do
          let(:locale) { 'de-de' }

          it_behaves_like 'correct result (custom sort)'
        end

        context 'when locale is en-us' do
          let(:locale) { 'en-us' }

          it_behaves_like 'correct result (custom sort)'
        end
      end
    end
  end
end
