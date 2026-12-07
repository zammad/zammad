# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'models/concerns/has_audit_logs_examples'
require 'models/application_model_examples'

RSpec.describe Overview, type: :model do
  it_behaves_like 'HasAuditLogs', update_attribute: 'name', update_value: 'Some updated name'

  describe 'audit log ignored attributes' do
    before { Setting.set('system_init_done', true) }

    it 'creates no audit log entry for prio updates when overviews are reordered' do
      overview = create(:overview)

      expect { overview.update!(prio: 42) }
        .not_to change(AuditLog.where(auditable_type: 'Overview'), :count)
    end
  end

  it_behaves_like 'ApplicationModel',
                  can_assets:        { associations: :users, selectors: :condition },
                  can_create_update: { unique_name: false }
  it_behaves_like 'Association clears cache', association: :roles
  it_behaves_like 'Association clears cache', association: :users

  describe 'validation' do
    subject { build(:overview) }

    it { is_expected.to validate_presence_of(:roles) }
  end

  context 'link generation' do

    it 'generates from name' do
      overview = create(:overview, name: 'Not Shown Admin 2')
      expect(overview.link).to eq('not_shown_admin_2')
    end

    it 'ensures uniquenes' do
      overview1, overview2, overview3 = create_list(:overview, 3, name: 'Übersicht')

      expect(overview1.link).not_to eq(overview2.link)
      expect(overview1.link).not_to eq(overview3.link)
      expect(overview2.link).not_to eq(overview3.link)
    end

    context 'given link' do

      it 'keeps on create' do
        overview = create(:overview, name: 'Übersicht', link: 'my_overview')
        expect(overview.link).to eq('my_overview')
      end

      it 'keeps on update' do
        overview = create(:overview, name: 'Übersicht')
        overview.update!(link: 'my_overview_2')
        expect(overview.link).to eq('my_overview_2')
      end
    end

    context 'URL save' do

      it 'handles umlauts' do
        overview = create(:overview, name: 'Übersicht')
        expect(overview.link).to eq('ubersicht')
      end

      it 'handles spaces' do
        overview = create(:overview, name: "   Meine  Übersicht   \n")
        expect(overview.link).to eq('meine_ubersicht')
      end

      it 'handles special chars' do
        overview = create(:overview, name: 'Д дФ ф')
        expect(overview.link).to match(%r{^[a-z0-9-]{36}$})
      end

      it 'removes special char fallback if possible' do
        overview = create(:overview, name: ' Д дФ ф abc ')
        expect(overview.link).to eq('abc')
      end
    end
  end

  describe '#rearrangement' do

    it 'rearranges prio of other overviews on prio change' do

      overview1 = create(:overview, prio: 1)
      overview2 = create(:overview, prio: 2)
      overview3 = create(:overview, prio: 3)

      overview2.update!(prio: 3)

      overviews = described_class.reorder(prio: :asc).pluck(:id)

      expect(overviews.first).to eq(overview1.id)
      expect(overviews.second).to eq(overview3.id)
      expect(overviews.third).to eq(overview2.id)
    end

    context 'when the prios have gaps' do
      let!(:overviews) { [20, 84, 85, 90, 120].map { |prio| create(:overview, prio: prio) } }

      def prios
        overviews.map { |overview| overview.reload.prio }
      end

      it 'keeps the prio of all other overviews if the new prio is free' do
        overviews.fourth.update!(prio: 105)

        expect(prios).to eq([20, 84, 85, 105, 120])
      end

      it 'moves only the overview that has the new prio' do
        overviews.fourth.update!(prio: 120)

        expect(prios).to eq([20, 84, 85, 120, 119])
      end

      it 'moves the following overviews until a free prio is reached' do
        overviews.fifth.update!(prio: 84)

        expect(prios).to eq([20, 85, 86, 90, 84])
      end
    end
  end

  describe '#fill_prio' do
    before do
      described_class.destroy_all
    end

    it 'fill an empty prio with the maximum prio plus one' do
      overview1 = create(:overview, prio: 1)
      overview2 = create(:overview, prio: 200)
      overview3 = create(:overview, prio: nil)

      overviews = described_class.reorder(prio: :asc).pluck(:id)

      expect(overviews).to eq [overview1.id, overview2.id, overview3.id]
    end

    it 'sets first Overview priority as 0' do
      overview = create(:overview, prio: nil)

      expect(overview.prio).to be 0
    end

    it 'sets new Overview priority as +1' do
      create(:overview, prio: 123)

      overview_next = create(:overview, prio: nil)

      expect(overview_next.prio).to be 124
    end
  end

  describe 'Make conditions AND/OR and thus enable several conditions of same type #2185' do
    it 'does create overviews with the expert structure' do
      expect { create(:overview, :condition_expert) }.not_to raise_error
    end
  end

  describe 'order direction validation', :aggregate_failures do
    it 'accepts ASC and DESC (case-insensitive)' do
      expect(build(:overview, order: { by: 'created_at', direction: 'ASC' }, group_direction: 'desc')).to be_valid
    end

    it 'rejects a malicious order direction' do
      overview = build(:overview, order: { by: 'created_at', direction: "DESC, (SELECT CAST('x' AS integer))" })

      expect(overview).not_to be_valid
      expect(overview.errors.full_messages.join).to include('Invalid order direction')
    end

    it 'rejects a malicious group direction' do
      overview = build(:overview, group_direction: 'ASC; DROP TABLE tickets')

      expect(overview).not_to be_valid
      expect(overview.errors.full_messages.join).to include('Invalid order direction')
    end
  end

  describe '#attribute_to_references_hash' do
    it 'returns a hash with the overview name' do
      create(:object_manager_attribute_text, object_name: 'Ticket', name: 'custom_textfield')
      create(:overview, name: 'Test Overview', view: { 's' => %w[title custom_textfield] }, prio: nil)

      result = described_class.attribute_to_references_hash

      expect(result).to include('ticket.custom_textfield')
      expect(result['ticket.custom_textfield']).to include('Overview' => ['Test Overview'])
    end
  end
end
