# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe(FormUpdater::Updater) do
  it 'checks that form updater supports a list' do
    expect(described_class.updaters.sort_by(&:name)).to include(FormUpdater::Updater::Ticket::Create,
                                                                FormUpdater::Updater::User::Create,
                                                                FormUpdater::Updater::User::Edit,
                                                                FormUpdater::Updater::Organization::Edit,
                                                                FormUpdater::Updater::KnowledgeBase::Edit,
                                                                FormUpdater::Updater::KnowledgeBase::Category::Create,
                                                                FormUpdater::Updater::KnowledgeBase::Category::Edit)
  end

  it 'requires every updater to declare its permissions' do
    expect { described_class.required_permissions }.to raise_error(RuntimeError, %r{needs to declare})
  end

  context 'with a setting that changes while a list of a relation field is built', :aggregate_failures do
    let(:admin) { create(:admin) }
    let(:owner) { create(:agent, firstname: 'Carla', lastname: 'Agent') }

    def owner_options
      updater = FormUpdater::Updater::GuidedSetup::EmailInbound.new(
        context: { current_user: admin }, relation_fields: [{ name: 'owner_id' }], meta: {}, data: {}
      )
      allow(updater).to receive(:defined_relation_fields).and_return('owner_id' => { name: 'owner_id', relation: 'Owner', filter_ids: [owner.id] })
      updater.authorized?

      updater.resolve[:fields]['owner_id'][:options]
    end

    it 'keeps the list in the format its key names, so that a later request gets its own' do
      # After the key is read and before the list is built: the cache is asked in between.
      changed = false
      allow(Rails.cache).to receive(:read).and_wrap_original do |original, *args|
        if !changed && args.first.to_s.start_with?('FormUpdater::OptionCache')
          changed = true
          Setting.set('user_name_format', 'last_first')
        end

        original.call(*args)
      end

      # Back again once the list is built, before its key is read once more.
      allow(FormUpdater::Relation::Owner).to receive(:new).and_wrap_original do |original, **args|
        original.call(**args).tap do |relation|
          allow(relation).to receive(:options).and_wrap_original do |options|
            options.call.tap { Setting.set('user_name_format', 'first_last') }
          end
        end
      end

      expect(owner_options).to eq([{ value: owner.id, label: 'Carla Agent' }])
      expect(owner_options).to eq([{ value: owner.id, label: 'Carla Agent' }])
    end
  end

  describe 'the relation fields a request names', :aggregate_failures do
    let(:group) { create(:group) }
    let(:other_group) { create(:group) }
    let(:agent)       { create(:agent, groups: [group, other_group]) }

    # A group the agent may not see, which no request gets listed.
    before { create(:group) }

    def fields_of(updater_class, user:, relation_fields:)
      updater = updater_class.new(context: { current_user: user }, relation_fields:, meta: { form_id: SecureRandom.uuid }, data: {})
      updater.authorized?

      updater.resolve[:fields]
    end

    it 'lists the foreign keys of the model that a relation class lists, as the server narrows them' do
      fields = fields_of(FormUpdater::Updater::Ticket::TimeAccounting, user: agent, relation_fields: [
                           { name: 'group_id', relation: 'Owner', filter_ids: [other_group.id] },
                           { name: 'other_owner_id', relation: 'Owner', filter_ids: [agent.id] },
                           { name: 'customer_id', relation: 'Owner', filter_ids: [agent.id] },
                         ])

      expect(fields['group_id'][:options].pluck(:value)).to contain_exactly(group.id, other_group.id)
      expect(fields.keys).not_to include('other_owner_id', 'customer_id')
    end

    it 'lists none for an updater without a model' do
      fields = fields_of(FormUpdater::Updater::GuidedSetup::EmailInbound, user: create(:admin), relation_fields: [{ name: 'owner_id', relation: 'Owner', filter_ids: [agent.id] }])

      expect(fields).not_to have_key('owner_id')
    end

    it 'creates no lookup for a model without custom attributes' do
      ObjectLookup.where(name: 'KnowledgeBase::Answer').destroy_all
      updater = FormUpdater::Updater::KnowledgeBase::Answer::Create.new(context: { current_user: agent }, relation_fields: [{ name: 'categoryId' }], meta: {}, data: {})

      expect { expect(updater.relation_fields).to be_empty }.not_to change(ObjectLookup, :count)
    end
  end

  context 'with an id for an updater without an object' do
    subject(:updater) do
      FormUpdater::Updater::GuidedSetup::EmailInbound.new(
        context:         { current_user: create(:admin) },
        relation_fields: [],
        meta:            {},
        data:            {},
        id:              Gql::ZammadSchema.id_from_object(create(:ticket)),
      )
    end

    it 'refuses it with a regular error' do
      expect { updater.authorized? }.to raise_error(RuntimeError, %r{has no object type})
    end
  end
end
