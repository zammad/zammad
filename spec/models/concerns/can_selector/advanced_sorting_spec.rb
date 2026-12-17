# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe CanSelector::AdvancedSorting do
  let(:object)   { Ticket }
  let(:locale)   { 'de-de' }
  let(:instance) { described_class.new(input, locale, object) }

  describe '#calculate_sorting' do
    context 'when sorting according to a string' do
      let(:input) { 'number ASC' }

      it 'returns a string' do
        expect(instance.calculate_sorting).to eq(input)
      end

    end

    context 'when sorting according to a hash' do
      let(:input) { { column: 'article_count', direction: 'ASC' } }

      it 'returns the calculated option' do
        expect(instance.calculate_sorting).to eq('"tickets"."article_count" ASC')
      end

      it 'forwards given arguments to sorting backend' do
        allow(CanSelector::AdvancedSorting::DefaultSort).to receive(:new).and_call_original

        instance.calculate_sorting

        expect(CanSelector::AdvancedSorting::DefaultSort)
          .to have_received(:new)
          .with(input, locale, object)
          .once
      end
    end

    context 'when sorting according to an array' do
      let(:input) do
        [
          { column: 'article_count', direction: 'ASC' },
          'title DESC',
        ]
      end

      it 'returns parsed array members in the same order' do
        expect(instance.calculate_sorting)
          .to eq([
                   '"tickets"."article_count" ASC',
                   'title DESC',
                 ])
      end

      it 'forwards given arguments to sorting backend' do
        allow(CanSelector::AdvancedSorting::DefaultSort).to receive(:new).and_call_original

        instance.calculate_sorting

        expect(CanSelector::AdvancedSorting::DefaultSort)
          .to have_received(:new)
          .with(input[0], locale, object)
          .once
      end
    end

    context 'when sorting by a multi value attribute', db_strategy: :reset do
      let(:input) { { column: object_manager_attribute.name, direction: 'ASC' } }

      let(:object_manager_attribute) do
        attr = ObjectManager::Attribute.add(attributes_for(factory))

        ObjectManager::Attribute.migration_execute(false)

        attr
      end

      context 'when the attribute is a multiselect' do
        let(:factory) { :object_manager_attribute_multiselect }

        it 'uses the multiselect sorter' do
          allow(CanSelector::AdvancedSorting::MultiSelectFieldSort).to receive(:new).and_call_original

          instance.calculate_sorting

          expect(CanSelector::AdvancedSorting::MultiSelectFieldSort).to have_received(:new).with(input, locale, object).once
        end
      end

      context 'when the attribute is a multi tree select' do
        let(:factory) { :object_manager_attribute_multi_tree_select }

        it 'uses the multi tree select sorter' do
          allow(CanSelector::AdvancedSorting::MultiTreeSelectFieldSort).to receive(:new).and_call_original

          instance.calculate_sorting

          expect(CanSelector::AdvancedSorting::MultiTreeSelectFieldSort).to have_received(:new).with(input, locale, object).once
        end
      end
    end
  end
end
