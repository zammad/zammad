# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Desktop > Ticket > History', app: :desktop_view, authenticated_as: :agent, type: :playwright do
  let(:group)  { create(:group) }
  let(:agent)  { create(:agent, groups: [group]) }
  let(:ticket) { create(:ticket, group:, title: 'Printer does not work') }

  def open_history
    content_sidebar.get_by_role('button', name: 'Action menu button').click
    page.get_by_role('menuitem', name: 'History').click
    wait_for_query('ticketHistory')
  end

  context 'when an AI agent changed the ticket' do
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
    before do
      setup_ai_provider('open_ai', token: 'token')

      allow_any_instance_of(Service::AI::Feature::AIAgent)
        .to receive(:execute)
        .and_return(Service::AI::Feature::Result[content: ai_result_content, stored_result: nil, fresh: true, ai_analytics_run:])

      Service::AI::Agent::Run.execute(ai_agent:, ticket:)
    end

    it 'explains the change and takes feedback on it without changing the ticket', :aggregate_failures do
      open_desktop_ticket(ticket)
      open_history

      history = flyout('History')

      expect(history).to contain_text('AI agent: Ticket triage')

      expect do
        history.get_by_role('button', name: 'Explain', exact: true).click

        expect(history).to contain_text('The customer cannot print and asks for help as soon as possible.')

        history.get_by_role('button', name: 'Negative feedback', exact: true).click
        history.get_by_role('textbox').fill('The printer is not urgent.')
        history.get_by_role('button', name: 'Submit comment', exact: true).click

        expect(history).to contain_text('Thank you for your feedback.')
      end.to not_change { ticket.reload.attributes }.and not_change { History.where(o_id: ticket.id).count }

      expect(ai_analytics_run.usages.find_by(user: agent)).to have_attributes(rating: false, comment: 'The printer is not urgent.')

      page.reload
      wait_for_form_to_settle("form-ticket-edit-#{ticket.id}")
      open_history

      flyout('History').get_by_role('button', name: 'Explain', exact: true).click

      expect(flyout('History')).to contain_text('You have already provided feedback, thank you.')
      expect(flyout('History').get_by_role('button', name: 'Negative feedback', exact: true)).to have_count(0)
    end
  end
end
