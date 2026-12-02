# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe User, '.search', :aggregate_failures do
  let(:agent)   { create(:agent) }
  let!(:person) { create(:customer, firstname: 'Max', lastname: 'Huber', email: 'mh@example.test', login: 'mh', note: 'Reception contact') }

  def search(query, **)
    described_class.search(current_user: agent, query:, full: false, **).map(&:to_i)
  end

  it 'matches full names in either order without changing other text searches' do
    ['Max Huber', 'huber max', 'ax Hub', 'mh@example.test', 'Reception contact'].each do |query|
      expect(search(query)).to include(person.id), query
    end
  end

  it 'pages namesakes and counts the complete result' do
    namesake = create(:customer, firstname: 'Max', lastname: 'Huber')

    result = described_class.search(current_user: agent, query: 'Max Huber', full: false, with_total_count: true,
                                    sort_by: 'id', order_by: 'asc', limit: 1)

    expect(result).to eq(object_ids: [person.id], total_count: 2)
    expect(search('Max Huber', sort_by: 'id', order_by: 'asc', limit: 1, offset: 1)).to eq([namesake.id])
  end

  it 'keeps ID and role restrictions when matching a full name' do
    expect(search('Max Huber', ids: [agent.id])).to be_empty
    expect(search('Max Huber', role_ids: agent.role_ids)).to be_empty
    expect(described_class.search(current_user: person, query: 'Max Huber')).to be_nil
  end

  it 'treats SQL wildcard characters literally' do
    person.update!(firstname: 'Max%', lastname: 'Hu_er')

    expect(search('Max% Hu_er')).to eq([person.id])
    expect(search('Max_ Hu%er')).to be_empty
  end

  describe 'role filter' do
    let(:firstname)    { "RoleFilter#{SecureRandom.hex(8)}" }
    let!(:other_agent) { create(:agent, firstname:) }
    let!(:customer)    { create(:customer, firstname:) }

    shared_examples 'filtering by role' do
      it 'is not restricted by role without role ids or permissions' do
        expect(search(firstname)).to contain_exactly(other_agent.id, customer.id)
      end

      it 'filters by role ids' do
        expect(search(firstname, role_ids: [Role.lookup(name: 'Agent').id])).to contain_exactly(other_agent.id)
      end

      it 'filters by permissions' do
        expect(search(firstname, permissions: ['ticket.customer'])).to contain_exactly(customer.id)
      end

      context 'with role ids and permissions' do
        let(:agent_role_id) { Role.lookup(name: 'Agent').id }

        it 'returns the users of either' do
          expect(search(firstname, role_ids: [agent_role_id], permissions: ['ticket.customer'])).to contain_exactly(other_agent.id, customer.id)
          expect(search(firstname, role_ids: agent_role_id, permissions: ['ticket.customer'])).to contain_exactly(other_agent.id, customer.id)
          expect(search(firstname, role_ids: agent_role_id.to_s, permissions: ['ticket.customer'])).to contain_exactly(other_agent.id, customer.id)
        end

        it 'ignores a blank role id' do
          expect(search(firstname, role_ids: '', permissions: ['ticket.customer'])).to contain_exactly(customer.id)
        end
      end

      context 'with an empty role filter' do
        it 'returns nobody for permissions that no active role holds' do
          expect(search(firstname, permissions: ['does.not.exist'])).to be_empty
        end

        it 'returns nobody for an empty list of role ids' do
          expect(search(firstname, role_ids: [])).to be_empty
          expect(search(firstname, role_ids: [''])).to be_empty
        end

        it 'returns nobody for a blank role id' do
          expect(search(firstname, role_ids: '')).to be_empty
        end
      end
    end

    context 'with the database' do
      it_behaves_like 'filtering by role'
    end

    context 'with Elasticsearch', searchindex: true do
      before do
        searchindex_model_reload([described_class])
      end

      it_behaves_like 'filtering by role'
    end
  end
end
