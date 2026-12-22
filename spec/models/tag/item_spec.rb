# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Tag::Item, type: :model do
  subject(:item) { create(:'tag/item') }

  it { is_expected.to validate_uniqueness_of(:name) }

  it 'rejects a duplicate name at database level' do
    expect { build(:tag_item, name: item.name).save!(validate: false) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  describe '.lookup_by_name_and_create' do
    context 'when another transaction has committed the name since the lookup' do
      before do
        item
        allow(described_class).to receive(:lookup).and_return(nil)
      end

      it 'returns the committed item' do
        expect(described_class.lookup_by_name_and_create(item.name)).to eq(item)
      end
    end

    context 'when another transaction creates the name concurrently', :ensure_threads_exited do
      self.use_transactional_tests = false

      after { described_class.where(name: 'Concurrent tag').delete_all }

      it 'returns the item of the other transaction and keeps its own transaction usable' do
        with_uncommitted_concurrent_write(-> { described_class.create!(name: 'Concurrent tag') }) do |concurrent_item|
          ActiveRecord::Base.transaction do
            expect(described_class.lookup_by_name_and_create('Concurrent tag')).to eq(concurrent_item)
          end
        end
      end

      it 'does not lock the item of the other transaction until its own transaction commits' do
        with_uncommitted_concurrent_write(-> { described_class.create!(name: 'Concurrent tag') }) do |concurrent_item|
          ActiveRecord::Base.transaction do
            described_class.lookup_by_name_and_create('Concurrent tag')

            expect { key_share_lock_on_another_connection(concurrent_item) }.not_to raise_error
          end
        end
      end

      # The foreign key check of a tag insert takes this lock on the item.
      def key_share_lock_on_another_connection(item)
        Thread.new do
          described_class.connection_pool.with_connection do
            described_class.where(id: item.id).lock('FOR KEY SHARE NOWAIT').pick(:id)
          end
        end.join
      end
    end
  end

  describe '.rename' do
    let!(:ticket) { create(:ticket) }

    before do
      Overview.destroy_all
      Trigger.destroy_all
      Job.destroy_all
      PostmasterFilter.destroy_all
    end

    shared_examples 'touching the tagged object' do
      it 'touches the tagged object' do
        expect { described_class.rename(id: item.id, name: new_name) }
          .to change { ticket.reload.updated_at }
      end

      # Inside of it every touched object stays locked until the rename has finished.
      it 'touches the tagged object outside of its transaction' do
        open_transactions = described_class.connection.open_transactions
        during_touch      = []

        allow(Tag).to receive(:touch_reference_by_params) { during_touch << described_class.connection.open_transactions }

        described_class.rename(id: item.id, name: new_name)

        expect(during_touch).to eq([open_transactions])
      end
    end

    context 'when given a unique item name' do
      it 'updates the name on the Tag::Item' do
        expect { described_class.rename(id: item.id, name: 'foo') }
          .to change { item.reload.name }.to('foo')
      end

      it 'strips trailing/leading whitespace' do
        expect { described_class.rename(id: item.id, name: '  foo ') }
          .to change { item.reload.name }.to('foo')
      end

      context 'with a tagged object' do
        let(:new_name) { 'foo' }

        before { create(:tag, o: ticket, tag_item: item) }

        it_behaves_like 'touching the tagged object'
      end
    end

    context 'when given a conflicting/existing item name' do
      let!(:item_2)  { create(:'tag/item', name: 'foo') }
      let(:new_name) { item_2.name }

      context 'with no redundant tags' do
        let!(:tag) { create(:tag, o: ticket, tag_item: item) }

        it 'reassigns all tags from old-name item to new-name item' do
          expect { described_class.rename(id: item.id, name: item_2.name) }
            .to change { tag.reload.tag_item }.to(item_2)
            .and change { ticket.reload.tag_list }.to([item_2.name])
        end

        it 'strips trailing/leading whitespace' do
          expect { described_class.rename(id: item.id, name: "  #{item_2.name} ") }
            .to change { tag.reload.tag_item }.to(item_2)
            .and change { ticket.reload.tag_list }.to([item_2.name])
        end

        it_behaves_like 'touching the tagged object'
      end

      context 'with redundant tags' do
        let!(:tags) do
          [create(:tag, o: ticket, tag_item: item),
           create(:tag, o: ticket, tag_item: item_2)]
        end

        it 'removes the tag assigned to old-name item' do
          expect { described_class.rename(id: item.id, name: item_2.name) }
            .to change { Tag.exists?(id: tags.first.id) }.to(false)
            .and change { ticket.reload.tag_list }.to([item_2.name])
        end

        it 'strips trailing/leading whitespace' do
          expect { described_class.rename(id: item.id, name: "  #{item_2.name} ") }
            .to change { Tag.exists?(id: tags.first.id) }.to(false)
            .and change { ticket.reload.tag_list }.to([item_2.name])
        end

        it_behaves_like 'touching the tagged object'
      end

      it 'deletes the original item' do
        expect { described_class.rename(id: item.id, name: item_2.name) }
          .to change { described_class.exists?(name: item.name) }.to(false)
      end

      context 'with references to the old-name item' do
        let!(:trigger) { create(:trigger, condition: { 'ticket.tags' => { operator: 'contains one', value: item.name } }) }
        let!(:macro)   { create(:macro, perform: { 'ticket.tags' => { operator: 'add', value: "#{item.name}, #{item_2.name}" } }) }

        it 'updates a reference with the existing tag name' do
          expect { described_class.rename(id: item.id, name: item_2.name) }
            .to change { trigger.reload.condition['ticket.tags'][:value] }
            .from(item.name).to(item_2.name)
        end

        it 'does not list the existing tag name twice' do
          expect { described_class.rename(id: item.id, name: item_2.name) }
            .to change { macro.reload.perform['ticket.tags'][:value] }
            .to(item_2.name)
        end
      end
    end

    context 'when an object referencing the tag cannot be saved' do
      let!(:tag)      { create(:tag, o: ticket, tag_item: item) }
      let!(:overview) { create(:overview, condition: { 'ticket.tags' => { operator: 'contains one', value: item.name } }) }

      shared_examples 'rolling back the rename' do
        it 'raises, names the object and leaves the tag and all references unchanged', :aggregate_failures do
          old_name = item.name

          expect { described_class.rename(id: item.id, name: new_name) }
            .to raise_error(Exceptions::UnprocessableContent) { |e| expect(e.content).to contain_exactly(start_with("Trigger / #{trigger.name} (##{trigger.id}): ")) }

          expect(item.reload.name).to eq(old_name)
          expect(tag.reload.tag_item).to eq(item)
          expect(overview.reload.condition['ticket.tags'][:value]).to eq(old_name)
        end
      end

      shared_examples 'rolling back a rename and a merge' do
        context 'with a unique item name' do
          let(:new_name) { 'foo' }

          it_behaves_like 'rolling back the rename'
        end

        context 'with a conflicting/existing item name' do
          let(:new_name) { create(:'tag/item', name: 'foo').name }

          it_behaves_like 'rolling back the rename'
        end
      end

      context 'when saving it raises' do
        let!(:trigger) { create(:trigger, condition: { 'ticket.tags' => { operator: 'contains one', value: item.name } }) }

        before do
          trigger.update_columns(condition: trigger.condition.merge('ticket.title' => { operator: 'invalid', value: 'foo' }))
        end

        it_behaves_like 'rolling back a rename and a merge'
      end

      context 'when it fails a validation' do
        let!(:trigger) { create(:trigger, perform: { 'ticket.tags' => { operator: 'add', value: item.name } }) }

        before do
          trigger.update_columns(perform: trigger.perform.merge('ticket.owner_id' => { pre_condition: 'specific', value: '' }))
        end

        it_behaves_like 'rolling back a rename and a merge'
      end
    end

    context 'when the new name is not valid' do
      let!(:overview) { create(:overview, condition: { 'ticket.tags' => { operator: 'contains one', value: item.name } }) }

      ['foo, bar', 'foo*', ' '].each do |new_name|
        it "raises for #{new_name.inspect} and leaves the tag and its references unchanged", :aggregate_failures do
          old_name = item.name

          expect { described_class.rename(id: item.id, name: new_name) }
            .to raise_error(ActiveRecord::RecordInvalid)

          expect(item.reload.name).to eq(old_name)
          expect(overview.reload.condition['ticket.tags'][:value]).to eq(old_name)
        end
      end
    end

    context 'when the new name is longer than the column' do
      let!(:overview) { create(:overview, condition: { 'ticket.tags' => { operator: 'contains one', value: item.name } }) }

      it 'updates the references with the name as stored' do
        described_class.rename(id: item.id, name: 'a' * 300)

        expect(overview.reload.condition['ticket.tags'][:value]).to eq(item.reload.name).and eq('a' * 250)
      end
    end

    shared_examples 'updating references to tag names' do |object_klass:, method:, label: 'ticket.tags'|
      subject(:item) { create(:'tag/item', name: 'test1') }

      context "with reference to renamed tag in its #{method} hash (contains-one)" do
        let(:object)      { create(object_klass.name.underscore, method => { label => tag_matcher }) }
        let(:tag_matcher) { { operator: 'contains one', value: 'test1' } }

        it 'updates reference with new tag name' do
          expect { described_class.rename(id: item.id, name: 'test1_renamed') }
            .to change { object.reload.send(method)[label][:value] }
            .from('test1').to('test1_renamed')
        end

        if method == :condition
          context 'with expert mode in conditions' do
            let(:object) do
              create(object_klass.name.underscore,
                     condition: {
                       operator:   'AND',
                       conditions: [
                         {
                           name:     label,
                           operator: 'contains one',
                           value:    'test1',
                         },
                       ]
                     })
            end

            it 'updates reference with new tag name' do
              expect { described_class.rename(id: item.id, name: 'test1_renamed') }
                .to change { object.reload.send(method)[:conditions].first[:value] }
                .from('test1').to('test1_renamed')
            end
          end

          context 'with expert mode in conditions (nested)' do
            let(:object) do
              create(object_klass.name.underscore,
                     condition: {
                       'operator'   => 'OR',
                       'conditions' => [
                         {
                           'name'     => label,
                           'operator' => 'contains one',
                           'value'    => 'test2',
                         },
                         {
                           'operator'   => 'NOT',
                           'conditions' => [
                             {
                               'name'     => label,
                               'operator' => 'contains one',
                               'value'    => 'test1',
                             },
                           ],
                         },
                       ],
                     })
            end

            it 'updates reference with new tag name' do
              expect { described_class.rename(id: item.id, name: 'test1_renamed') }
                .to change { object.reload.send(method)[:conditions][1][:conditions].first[:value] }
                .from('test1').to('test1_renamed')
            end
          end
        end
      end

      context "with reference to renamed tag in its #{method} hash (contains-all)" do
        let(:object) { create(object_klass.name.underscore, method => { label => tag_matcher }) }
        let(:tag_matcher) { { operator: 'contains all', value: 'test1, test2, test3' } }

        it 'updates reference with new tag name' do
          expect { described_class.rename(id: item.id, name: 'test1_renamed') }
            .to change { object.reload.send(method)[label][:value] }
            .from('test1, test2, test3').to('test1_renamed, test2, test3')
        end

        if method == :condition
          context 'with expert mode in conditions' do
            let(:object) do
              create(object_klass.name.underscore,
                     condition: {
                       operator:   'AND',
                       conditions: [
                         {
                           name:     label,
                           operator: 'contains all',
                           value:    'test1, test2, test3',
                         },
                       ]
                     })
            end

            it 'updates reference with new tag name' do
              expect { described_class.rename(id: item.id, name: 'test1_renamed') }
                .to change { object.reload.send(method)[:conditions].first[:value] }
                .from('test1, test2, test3').to('test1_renamed, test2, test3')
            end
          end

          context 'with expert mode in conditions (nested)' do
            let(:object) do
              create(object_klass.name.underscore,
                     condition: {
                       'operator'   => 'OR',
                       'conditions' => [
                         {
                           'name'     => label,
                           'operator' => 'contains one',
                           'value'    => 'test2',
                         },
                         {
                           'operator'   => 'NOT',
                           'conditions' => [
                             {
                               'name'     => label,
                               'operator' => 'contains one',
                               'value'    => 'test1',
                             },
                           ],
                         },
                       ],
                     })
            end

            it 'updates reference with new tag name' do
              expect { described_class.rename(id: item.id, name: 'test1_renamed') }
                .to change { object.reload.send(method)[:conditions][1][:conditions].first[:value] }
                .from('test1').to('test1_renamed')
            end
          end
        end
      end
    end

    context 'for Overview object' do
      include_examples 'updating references to tag names', object_klass: Overview, method: :condition
    end

    context 'for Trigger object' do
      include_examples 'updating references to tag names', object_klass: Trigger, method: :condition
      include_examples 'updating references to tag names', object_klass: Trigger, method: :perform
    end

    context 'for scheduler (Job) object' do
      include_examples 'updating references to tag names', object_klass: Job, method: :condition
      include_examples 'updating references to tag names', object_klass: Job, method: :perform
    end

    context 'for PostmasterFilter object' do
      include_examples 'updating references to tag names', object_klass: PostmasterFilter, method: :perform, label: 'x-zammad-ticket-tags'
      include_examples 'updating references to tag names', object_klass: PostmasterFilter, method: :perform, label: 'x-zammad-ticket-followup-tags'

      context 'with the mail header in another letter case' do
        let(:item)    { create(:'tag/item', name: 'test1') }
        let!(:filter) { create(:postmaster_filter, perform: { 'X-Zammad-Ticket-Tags' => { operator: 'add', value: 'test1' } }) }

        it 'updates reference with new tag name' do
          expect { described_class.rename(id: item.id, name: 'test1_renamed') }
            .to change { filter.reload.perform['X-Zammad-Ticket-Tags'][:value] }
            .from('test1').to('test1_renamed')
        end
      end
    end

    context 'for Macro object' do
      include_examples 'updating references to tag names', object_klass: Macro, method: :perform
    end

    context 'for Sla object' do
      include_examples 'updating references to tag names', object_klass: Sla, method: :condition
    end

    context 'for Report::Profile object' do
      include_examples 'updating references to tag names', object_klass: Report::Profile, method: :condition
    end

    context 'for CoreWorkflow object' do
      include_examples 'updating references to tag names', object_klass: CoreWorkflow, method: :condition_saved
      include_examples 'updating references to tag names', object_klass: CoreWorkflow, method: :condition_selected

      context 'with the tags as an array value' do
        let(:item)     { create(:'tag/item', name: 'test1') }
        let!(:item_2)  { create(:'tag/item', name: 'test2') }
        let!(:workflow) do
          create(:core_workflow,
                 condition_saved:    { 'ticket.tags' => { operator: 'contains one', value: %w[test1 test3] } },
                 condition_selected: { 'ticket.tags' => { operator: 'contains all', value: %w[test1 test2] } })
        end

        it 'updates the references with the new tag name', :aggregate_failures do
          described_class.rename(id: item.id, name: 'test1_renamed')

          expect(workflow.reload.condition_saved['ticket.tags'][:value]).to eq(%w[test1_renamed test3])
          expect(workflow.condition_selected['ticket.tags'][:value]).to eq(%w[test1_renamed test2])
        end

        it 'updates the references with the existing tag name without listing it twice', :aggregate_failures do
          described_class.rename(id: item.id, name: item_2.name)

          expect(workflow.reload.condition_saved['ticket.tags'][:value]).to eq(%w[test2 test3])
          expect(workflow.condition_selected['ticket.tags'][:value]).to eq(%w[test2])
        end
      end
    end

    context 'for Template object' do
      include_examples 'updating references to tag names', object_klass: Template, method: :options
    end

    context 'for AI::Agent object' do
      let(:item)    { create(:'tag/item', name: 'test1') }
      let!(:item_2) { create(:'tag/item', name: 'test2') }

      let!(:ai_agent) do
        create(:ai_agent, action_definition: {
                 mapping:    { 'ticket.tags' => { operator: 'add', value: 'test1, test3' } },
                 conditions: [
                   {
                     condition: { is_spam: true },
                     mapping:   { 'ticket.tags' => { operator: 'remove', value: 'test1, test2' } },
                   },
                 ],
               })
      end

      let!(:other_ai_agent) do
        create(:ai_agent, action_definition: {
                 mapping: { 'ticket.tags' => { operator: 'add', value: '#{ai_agent_result.tags}' } }, # rubocop:disable Lint/InterpolationCheck
               })
      end

      it 'updates the references with the new tag name', :aggregate_failures do
        described_class.rename(id: item.id, name: 'test1_renamed')

        expect(ai_agent.reload.action_definition.dig('mapping', 'ticket.tags', 'value')).to eq('test1_renamed, test3')
        expect(ai_agent.action_definition.dig('conditions', 0, 'mapping', 'ticket.tags', 'value')).to eq('test1_renamed, test2')
      end

      it 'updates the references with the existing tag name without listing it twice', :aggregate_failures do
        described_class.rename(id: item.id, name: item_2.name)

        expect(ai_agent.reload.action_definition.dig('mapping', 'ticket.tags', 'value')).to eq('test2, test3')
        expect(ai_agent.action_definition.dig('conditions', 0, 'mapping', 'ticket.tags', 'value')).to eq('test2')
      end

      it 'keeps the rest of the action definition and an agent that does not name the tag as they are', :aggregate_failures do
        expect { described_class.rename(id: item.id, name: 'test1_renamed') }
          .not_to change { other_ai_agent.reload.attributes }

        expect(ai_agent.reload.action_definition).to eq(
          'mapping'    => { 'ticket.tags' => { 'operator' => 'add', 'value' => 'test1_renamed, test3' } },
          'conditions' => [
            {
              'condition' => { 'is_spam' => true },
              'mapping'   => { 'ticket.tags' => { 'operator' => 'remove', 'value' => 'test1_renamed, test2' } },
            },
          ],
        )
      end

      context 'with an action definition of another shape' do
        before do
          ai_agent.update!(action_definition: { mapping: { 'ticket.tags' => 'test1' }, conditions: ['test1', { mapping: 'test1' }] })
        end

        it 'renames the tag and leaves the definition as it is' do
          expect { described_class.rename(id: item.id, name: 'test1_renamed') }
            .to change { item.reload.name }.to('test1_renamed')
            .and not_change { ai_agent.reload.action_definition }
        end
      end
    end

    context 'for a tag list with another spacing around the commas' do
      let(:item)      { create(:'tag/item', name: 'test1') }
      let!(:item_2)   { create(:'tag/item', name: 'test2') }
      let!(:template) { create(:template, options: { 'ticket.tags' => { operator: 'add', value: 'test1,test3' } }) }
      let!(:overview) { create(:overview, condition: { 'ticket.tags' => { operator: 'contains one', value: 'test3 ,  test1,test2' } }) }

      it 'updates the references with the new tag name', :aggregate_failures do
        described_class.rename(id: item.id, name: 'test1_renamed')

        expect(template.reload.options['ticket.tags'][:value]).to eq('test1_renamed, test3')
        expect(overview.reload.condition['ticket.tags'][:value]).to eq('test3, test1_renamed, test2')
      end

      it 'updates the references with the existing tag name without listing it twice', :aggregate_failures do
        described_class.rename(id: item.id, name: item_2.name)

        expect(template.reload.options['ticket.tags'][:value]).to eq('test2, test3')
        expect(overview.reload.condition['ticket.tags'][:value]).to eq('test3, test2')
      end
    end

    context 'for a setting with a ticket condition' do
      subject(:item) { create(:'tag/item', name: 'test1') }

      shared_examples 'updating the tag names of a setting' do |name:, value:, renamed:|
        context "with #{name}" do
          before do
            Setting.set(name, { condition: { 'ticket.tags' => { operator: 'contains all', value: } } })
          end

          it 'updates reference with new tag name' do
            expect { described_class.rename(id: item.id, name: 'test1_renamed') }
              .to change { Setting.get(name).dig(:condition, 'ticket.tags', :value) }
              .from(value).to(renamed)
          end
        end
      end

      include_examples 'updating the tag names of a setting',
                       name: 'ticket_auto_assignment_selector', value: 'test1, test2', renamed: 'test1_renamed, test2'
      include_examples 'updating the tag names of a setting',
                       name: 'ai_assistance_ticket_summary_selector', value: 'test1, test2', renamed: 'test1_renamed, test2'
      include_examples 'updating the tag names of a setting',
                       name: 'time_accounting_selector', value: %w[test1 test2], renamed: %w[test1_renamed test2]

      context 'with an expert mode condition' do
        before do
          Setting.set('ticket_auto_assignment_selector', {
                        condition: {
                          operator:   'AND',
                          conditions: [{ name: 'ticket.tags', operator: 'contains one', value: 'test1' }],
                        }
                      })
        end

        it 'updates reference with new tag name' do
          expect { described_class.rename(id: item.id, name: 'test1_renamed') }
            .to change { Setting.get('ticket_auto_assignment_selector')[:condition][:conditions].first[:value] }
            .from('test1').to('test1_renamed')
        end
      end
    end
  end

  describe '.remove' do
    let!(:user)   { create(:user) }
    let!(:ticket) { create(:ticket) }

    let!(:tags) do
      [create(:tag, tag_item: item, o: user),
       create(:tag, tag_item: item, o: ticket)]
    end

    it 'removes the specified Tag::Item' do
      expect { described_class.remove(item.id) }
        .to change { described_class.exists?(id: item.id) }.to(false)
    end

    it 'removes all associated Tags' do
      expect { described_class.remove(item.id) }
        .to change { Tag.exists?(id: tags.first.id) }.to(false)
        .and change { Tag.exists?(id: tags.second.id) }.to(false)
    end
  end

  describe '.filter_or_recommended' do
    before do
      allow(described_class).to receive(:recommended)
      allow(described_class).to receive(:filter_by_name)
    end

    it 'calls filter_by_name when query is present' do
      described_class.filter_or_recommended('query')
      expect(described_class).to have_received(:filter_by_name)
    end

    it 'calls recommended when query is empty' do
      described_class.filter_or_recommended('')
      expect(described_class).to have_received(:recommended)
    end
  end

  describe '.recommended' do
    before do
      create(:tag, o: create(:ticket), tag: 'once')
      3.times { create(:tag, o: create(:ticket), tag: 'thrice') }
      2.times { create(:tag, o: create(:ticket), tag: 'twice') }
    end

    it 'returns items descending by occurrence count' do
      expect(described_class.recommended.pluck(:name).select { |name| name.in?(%w[once twice thrice]) })
        .to eq(%w[thrice twice once])
    end
  end

  describe '.filter_by_name' do
    before do
      %w[tag test qwerty].each do |elem|
        create(:tag_item, name: elem)
      end
    end

    it 'returns items descending by occurrence count' do
      expect(described_class.filter_by_name('e').pluck(:name).select { |name| name.in?(%w[tag test qwerty]) })
        .to eq(%w[qwerty test])
    end
  end

  describe 'validations' do
    it 'does not allow comma in name' do
      item = described_class.new(name: 'tag,with,comma')
      item.valid?

      expect(item.errors[:name]).to be_present
    end

    it 'does not allow asterisk in name' do
      item = described_class.new(name: 'tag*with*asterisk')
      item.valid?

      expect(item.errors[:name]).to be_present
    end
  end
end
