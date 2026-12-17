# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe AIAnalyticsRunsRelatedObjectIndex, db_strategy: :reset, type: :db_migration do
  let(:columns) { %i[related_object_type related_object_id] }

  it 'is part of the base schema' do
    expect(index_exists?(:ai_analytics_runs, columns)).to be(true)
  end

  context 'when the system was set up without the index' do
    before { remove_index :ai_analytics_runs, columns }

    it 'adds the index' do
      expect { migrate }.to change { index_exists?(:ai_analytics_runs, columns) }.to(true)
    end
  end

  context 'when the system already has the index' do
    it 'keeps it' do
      expect { migrate }.not_to change { index_exists?(:ai_analytics_runs, columns) }.from(true)
    end
  end
end
