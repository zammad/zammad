# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Concerns::ListsRecords do
  subject(:service) { service_class.new(**arguments) }

  let(:service_class) do
    Class.new(Service::Base) do
      include Service::Concerns::ListsRecords

      lists TextModule, search_columns: %w[name keywords], sort_columns: %w[name keywords]
    end
  end

  let(:arguments) { {} }
  let(:names)     { service.execute.where(id: [greeting.id, farewell.id]).map(&:name) }
  let!(:greeting) { create(:text_module, name: 'Greeting', keywords: 'hello') }
  let!(:farewell) { create(:text_module, name: 'Farewell', keywords: 'bye') }

  before { UserInfo.current_user_id = create(:admin).id }

  it 'sorts by name' do
    expect(names).to eq(%w[Farewell Greeting])
  end

  context 'with a search term' do
    let(:arguments) { { search: 'bye' } }

    it 'returns only the records matching a search column' do
      expect(service.execute).to contain_exactly(farewell)
    end
  end

  context 'with an order' do
    let(:arguments) { { order_by: 'name', order_direction: 'desc' } }

    it 'sorts in that direction' do
      expect(names).to eq(%w[Greeting Farewell])
    end
  end

  context 'with an order by another sort column' do
    let(:arguments) { { order_by: 'keywords', order_direction: 'desc' } }

    before { greeting.update!(keywords: 'a') }

    it 'sorts by it' do
      expect(names).to eq(%w[Farewell Greeting])
    end
  end

  context 'with an order by a column that is no sort column' do
    let(:arguments) { { order_by: 'content', order_direction: 'desc' } }

    before { farewell.update!(content: 'z') }

    it 'sorts by the first sort column' do
      expect(names).to eq(%w[Greeting Farewell])
    end
  end

  it 'requires a current user' do
    expect(service_class.current_user_required).to be(true)
  end
end
