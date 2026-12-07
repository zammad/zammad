# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Issue6643ChecklistItemTextDefault, current_user_id: 1, db_strategy: :reset, type: :db_migration do
  let(:ticket) { create(:ticket) }

  context 'when the text columns have no default' do
    before do
      change_column_default :checklist_items, :text, nil
      change_column_default :checklist_template_items, :text, nil
      Checklist::Item.reset_column_information
      ChecklistTemplate::Item.reset_column_information
    end

    it 'adds the empty default' do
      expect { migrate }
        .to change { Checklist::Item.columns_hash['text'].default }.from(nil).to('')
        .and change { ChecklistTemplate::Item.columns_hash['text'].default }.from(nil).to('')
    end

    it 'allows creating a fresh checklist again', :aggregate_failures do
      expect { Checklist.create_fresh!(ticket) }.to raise_error(ActiveRecord::NotNullViolation)

      migrate

      expect(Checklist.create_fresh!(ticket).items).to contain_exactly(have_attributes(text: ''))
    end
  end

  context 'when the text columns already have the default' do
    it 'keeps it' do
      expect { migrate }
        .to not_change { Checklist::Item.columns_hash['text'].default }.from('')
        .and not_change { ChecklistTemplate::Item.columns_hash['text'].default }.from('')
    end
  end
end
