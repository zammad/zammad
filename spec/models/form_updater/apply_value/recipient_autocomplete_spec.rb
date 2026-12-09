# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe FormUpdater::ApplyValue::RecipientAutocomplete do
  describe '#apply_value' do
    subject(:field_result) do
      described_class
        .new(context: { current_user: }, data: {}, dirty_fields: [], result:)
        .apply_value(field: 'to', config: { 'value' => recipient })

      result['to']
    end

    let(:current_user) { create(:agent) }
    let(:result)       { { 'to' => {} } }

    context 'when the address belongs to a user and is stored in another case' do
      let(:recipient) { 'Notify+AbCdEf@Example.com' }

      before do
        create(:customer, firstname: 'Jane', lastname: 'Doe', email: 'notify+abcdef@example.com')
      end

      it 'keeps the address as stored and shows the name of the user' do
        expect(field_result).to eq(
          value:   ['Notify+AbCdEf@Example.com'],
          options: [{ value: 'Notify+AbCdEf@Example.com', label: 'Notify+AbCdEf@Example.com', heading: 'Jane Doe' }],
        )
      end
    end

    context 'when the address belongs to another user and the current user is a customer' do
      let(:current_user) { create(:customer) }
      let(:recipient)    { 'jane.doe@example.com' }

      before do
        create(:customer, firstname: 'Jane', lastname: 'Doe', email: 'jane.doe@example.com')
      end

      it 'keeps the address without the name of the user' do
        expect(field_result).to eq(
          value:   ['jane.doe@example.com'],
          options: [{ value: 'jane.doe@example.com', label: 'jane.doe@example.com' }],
        )
      end
    end

    context 'when the address belongs to no user but is part of the address of another one' do
      let(:recipient) { 'bob@example.com' }

      before do
        create(:customer, firstname: 'Jim', lastname: 'Bob', email: 'jimbob@example.com')
      end

      it 'keeps the address without the name of the other user' do
        expect(field_result).to eq(
          value:   ['bob@example.com'],
          options: [{ value: 'bob@example.com', label: 'bob@example.com' }],
        )
      end
    end

    context 'when the address is written in another string field of a user' do
      let(:recipient) { 'bob@example.com' }

      before do
        create(:customer, firstname: 'Jim', lastname: 'Bob', note: 'Former address: bob@example.com')
      end

      it 'keeps the address without the name of that user' do
        expect(field_result).to eq(
          value:   ['bob@example.com'],
          options: [{ value: 'bob@example.com', label: 'bob@example.com' }],
        )
      end
    end
  end
end
