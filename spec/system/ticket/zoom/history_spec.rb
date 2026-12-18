# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Ticket zoom > History', authenticated_as: :authenticate, time_zone: 'Europe/London', type: :system do
  describe 'Log Trigger and Scheduler in Ticket History #4604' do
    let(:ticket)  { create(:ticket, group: Group.find_by(name: 'Users')) }
    let(:trigger) { create(:trigger, condition: { 'ticket.action' => { 'operator' => 'is', 'value' => 'create' } }, perform: { 'ticket.title'=>{ 'value'=>'triggered' } }, activator: 'action', execution_condition_mode: 'selective') }

    def authenticate
      ticket && trigger
      TransactionDispatcher.commit
      true
    end

    before do
      visit "#ticket/zoom/#{ticket.id}"
    end

    it 'does show the changes of the trigger in the history' do
      click '.sidebar-header-headline'
      click 'li[data-type=ticket-history]'
      expect(page).to have_text("Trigger: #{trigger.name}")
      expect(page).to have_text('triggered')
    end
  end

  describe 'Ticket history shows html when updating articles #5168' do
    let(:old_body) { SecureRandom.uuid }
    let(:new_body) { SecureRandom.uuid }
    let(:ticket)   { create(:ticket, group: Group.first) }
    let(:article)  { create(:ticket_article, ticket: ticket, body: "<div><b>#{old_body}</b></div>", content_type: 'text/html') }

    def authenticate
      article.update(body: "<div><b>#{new_body}</b></div>")
      true
    end

    before do
      visit "#ticket/zoom/#{ticket.id}"
    end

    it 'does not show html in the ticket history', :aggregate_failures do
      click '.sidebar-header-headline'
      click 'li[data-type=ticket-history]'
      expect(page).to have_text(old_body)
      expect(page).to have_text(new_body)
      expect(page).to have_no_text('<div>')
      expect(page).to have_no_text('</div>')
    end
  end

  context 'when an AI agent changed the ticket' do
    let(:agent)  { create(:agent, groups: [Group.find_by(name: 'Users')]) }
    let(:ticket) { create(:ticket, group: Group.find_by(name: 'Users'), title: 'Printer does not work') }
    let(:ai_agent) do
      create(
        :ai_agent,
        name:              'Ticket triage',
        definition:        {
          'role_description' => 'Ticket triage',
          'instruction'      => 'Set the priority of the ticket.',
          'result_structure' => { 'priority_id' => 'integer' },
        },
        action_definition: {
          'mapping' => {
            'ticket.priority_id' => { 'value' => '#{ai_agent_result.priority_id}' }, # rubocop:disable Lint/InterpolationCheck
          },
        },
      )
    end
    let(:ai_analytics_run) do
      create(:ai_analytics_run, :stated_reason_requested, identifier: 'ai_agent', triggered_by: ai_agent, related_object: ticket, content: ai_result_content)
    end
    let(:ai_result_content) do
      {
        'reasoning'   => 'The customer cannot print and asks for help as soon as possible.',
        'priority_id' => Ticket::Priority.lookup(name: '3 high').id,
      }
    end

    # The answer of the AI is given, everything after it is the real execution.
    def authenticate
      setup_ai_provider('open_ai', token: 'token')

      allow_any_instance_of(Service::AI::Feature::AIAgent)
        .to receive(:execute)
        .and_return(Service::AI::Feature::Result[content: ai_result_content, stored_result: nil, fresh: true, ai_analytics_run:])

      Service::AI::Agent::Run.execute(ai_agent:, ticket:)

      agent
    end

    def open_history
      click '.sidebar-header-headline'
      click 'li[data-type=ticket-history]'
    end

    before do
      visit "#ticket/zoom/#{ticket.id}"
    end

    it 'explains the change and takes feedback on it without changing the ticket', :aggregate_failures do
      open_history

      expect do
        in_modal do
          expect(page).to have_text('AI Agent: Ticket triage')
            .and have_no_text('The customer cannot print and asks for help as soon as possible.')

          click_on 'Explain'

          expect(page).to have_text('The customer cannot print and asks for help as soon as possible.')
            .and have_text('Any feedback on this result?')
            .and have_no_button('Explain')

          click '.js-aiNegativeReaction'
          fill_in 'comment', with: 'The printer is not urgent.'
          click '.js-aiCommentSubmit'

          expect(page).to have_text('Thank you for your feedback.')
        end
      end.to not_change { ticket.reload.attributes }.and not_change { History.where(o_id: ticket.id).count }

      expect(ai_analytics_run.usages.find_by(user: agent)).to have_attributes(rating: false, comment: 'The printer is not urgent.')

      in_modal do
        click '.js-close'
      end

      open_history

      in_modal do
        click_on 'Explain'

        expect(page).to have_text('You have already provided feedback, thank you.')
          .and have_no_css('.js-aiNegativeReaction')
      end
    end

    context 'when the history is dismissed' do
      it 'closes after an explanation was only read' do
        open_history

        in_modal do
          click_on 'Explain'

          send_keys :escape
        end

        expect(page).to have_no_css('.modal')
      end

      it 'asks before a comment being written gets lost' do
        open_history

        in_modal disappears: false do
          click_on 'Explain'
          click '.js-aiNegativeReaction'
          fill_in 'comment', with: 'The printer is not urgent.'

          dismiss_confirm 'The form content has been changed. Do you want to close it and lose your changes?' do
            send_keys :escape
          end

          expect(page).to have_field('comment', with: 'The printer is not urgent.')
        end
      end

      it 'closes after the comment was submitted' do
        open_history

        in_modal do
          click_on 'Explain'
          click '.js-aiNegativeReaction'
          fill_in 'comment', with: 'The printer is not urgent.'
          click '.js-aiCommentSubmit'

          send_keys :escape
        end

        expect(page).to have_no_css('.modal')
      end

      it 'asks before a comment still being submitted gets lost' do
        response_gate = Queue.new

        open_history

        in_modal disappears: false do
          click_on 'Explain'
          click '.js-aiNegativeReaction'
          fill_in 'comment', with: 'The printer is not urgent.'

          allow_any_instance_of(Service::AI::Analytics::UpsertUsage).to receive(:execute) do
            response_gate.pop(timeout: 30)
            raise Exceptions::UnprocessableContent, 'The comment could not be stored.'
          end

          # Past the helpers of the suite, which would wait for the request to be answered.
          page.execute_script("$('.modal .js-aiCommentSubmit').trigger('click')")

          expect(page).to have_text('Thank you for your feedback.')

          dismiss_confirm 'The form content has been changed. Do you want to close it and lose your changes?' do
            page.send_keys :escape
          end

          response_gate.push(true)

          expect(page).to have_text('The comment could not be stored.')
            .and have_field('comment', with: 'The printer is not urgent.')
        end
      end

      it 'asks before a comment that could not be submitted gets lost' do
        open_history

        in_modal disappears: false do
          click_on 'Explain'
          click '.js-aiNegativeReaction'

          allow_any_instance_of(Service::AI::Analytics::UpsertUsage)
            .to receive(:execute)
            .and_raise(Exceptions::UnprocessableContent, 'The comment could not be stored.')

          fill_in 'comment', with: 'The printer is not urgent.'
          click '.js-aiCommentSubmit'

          expect(page).to have_text('The comment could not be stored.')
            .and have_field('comment', with: 'The printer is not urgent.')

          dismiss_confirm 'The form content has been changed. Do you want to close it and lose your changes?' do
            send_keys :escape
          end
        end
      end
    end

    context 'when the order changes while a comment is being written' do
      def authenticate
        super.tap do
          travel_to(1.minute.from_now) { ticket.update!(title: 'Printer works again') }
        end
      end

      it 'keeps the explanation and the comment', :aggregate_failures do
        open_history

        in_modal do
          expect(first('.js-historyEntry')).to have_text('AI Agent: Ticket triage')

          click_on 'Explain'
          click '.js-aiNegativeReaction'
          fill_in 'comment', with: 'The printer is not urgent.'

          click_on 'Change order'

          expect(first('.js-historyEntry')).to have_text('Printer works again')
          expect(page).to have_text('The customer cannot print and asks for help as soon as possible.')
            .and have_field('comment', with: 'The printer is not urgent.')

          click '.js-aiCommentSubmit'

          expect(page).to have_text('Thank you for your feedback.')
        end

        expect(ai_analytics_run.usages.where(user: agent)).to contain_exactly(have_attributes(rating: false, comment: 'The printer is not urgent.'))
      end
    end

    context 'when the AI agent ran twice within a short time' do
      let(:other_ai_analytics_run) do
        create(:ai_analytics_run, :stated_reason_requested, identifier: 'ai_agent', triggered_by: ai_agent, related_object: ticket, content: other_ai_result_content)
      end
      let(:other_ai_result_content) do
        {
          'reasoning'   => 'The customer can print again.',
          'priority_id' => Ticket::Priority.lookup(name: '1 low').id,
        }
      end

      def authenticate
        super.tap do
          allow_any_instance_of(Service::AI::Feature::AIAgent)
            .to receive(:execute)
            .and_return(Service::AI::Feature::Result[content: other_ai_result_content, stored_result: nil, fresh: true, ai_analytics_run: other_ai_analytics_run])

          Service::AI::Agent::Run.execute(ai_agent:, ticket:)
        end
      end

      it 'explains each execution on its own', :aggregate_failures do
        open_history

        in_modal do
          executions = all('.js-aiAgentExecution', count: 2)
          changes    = executions.map { |execution| find(id: execution.find_button('Explain')['aria-describedby']) }

          expect(changes.first).to have_text('3 high').and have_no_text('1 low')
          expect(changes.last).to have_text('1 low')

          within(executions.last) { click_on 'Explain' }

          expect(executions.last).to have_text('The customer can print again.')
          expect(page).to have_no_text('The customer cannot print and asks for help as soon as possible.')
            .and have_button('Explain', count: 1)

          within(executions.first) { click_on 'Explain' }

          expect(executions.first).to have_text('The customer cannot print and asks for help as soon as possible.')
        end
      end

      # Requests with the same id cancel each other, so two ratings given in a row could lose the first one.
      it 'sends the rating of each execution on its own', :aggregate_failures do
        open_history

        in_modal do
          executions = all('.js-aiAgentExecution', count: 2)
          executions.each { |execution| within(execution) { click_on 'Explain' } }

          page.execute_script(<<~JS)
            window.aiUsageRequestIds = []
            const request = App.Ajax.request
            App.Ajax.request = (params) => {
              if (params.url?.endsWith('/ai/analytics/usages')) window.aiUsageRequestIds.push(params.id)
              return request.call(App.Ajax, params)
            }
          JS

          executions.each { |execution| within(execution) { click '.js-aiPositiveReaction' } }

          expect(executions.first).to have_text('Thank you for your feedback.')
          expect(executions.last).to have_text('Thank you for your feedback.')
        end

        expect(page.evaluate_script('window.aiUsageRequestIds').uniq.size).to eq(2)
        expect(ai_analytics_run.usages.find_by(user: agent)).to have_attributes(rating: true)
        expect(other_ai_analytics_run.usages.find_by(user: agent)).to have_attributes(rating: true)
      end
    end
  end
end
