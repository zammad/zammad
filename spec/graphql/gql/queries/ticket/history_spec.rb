# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Queries::Ticket::History, timezone: 'Europe/Berlin', type: :graphql do
  context 'when fetching history of a ticket' do
    let(:group)  { create(:group) }
    let(:owner)  { create(:user) }
    let(:ticket) { create(:ticket, group:, owner:, created_by: owner) }

    let(:variables) { { ticketId: gql.id(ticket) } }

    let(:query) do
      <<~QUERY
        query ticketHistory($ticketId: ID!) {
          ticketHistory(ticketId: $ticketId) {
            createdAt
            records {
              issuer {
                ... on User {
                  fullname
                }
                ... on Trigger {
                  id
                  internalId
                  name
                }
                ... on Job {
                  id
                  internalId
                  name
                }
                ... on PostmasterFilter {
                  id
                  internalId
                  name
                }
                ... on ObjectClass {
                  klass
                  info
                }
              }
              events {
                createdAt
                action
                object {
                  ... on Ticket {
                    title
                  }
                  ... on TicketArticle {
                    body
                  }
                  ... on ObjectClass {
                    klass
                    info
                  }
                }
                attribute
                changes
              }
            }
          }
        }
      QUERY
    end

    before do
      Time.use_zone('UTC') do
        freeze_time

        travel_to(2.days.ago) do
          ticket
          ticket.update!(title: 'New title', updated_by: create(:agent))
        end

        travel_to(1.day.ago) do
          ticket.update!(title: 'Another title', updated_by: create(:agent))
        end
      end
      gql.execute(query, variables:)
    end

    it_behaves_like 'graphql responds with error if unauthenticated'

    context 'with authenticated session', authenticated_as: :authenticated do
      context 'when user has no access to ticket' do
        let(:authenticated) { create(:agent) }

        it 'raises an error' do
          expect(gql.result.error_type).to eq(Exceptions::Forbidden)
        end
      end

      context 'when user has access to ticket' do
        let(:authenticated) { create(:agent, groups: [group]) }

        it 'returns history records grouped by day', :aggregate_failures do
          events = gql.result.data.map { |day| day['records'].flat_map { |record| record['events'] }.map { |event| event.values_at('action', 'attribute') } }

          expect(events.length).to eq(2)
          expect(events.first).to contain_exactly(['created', nil], %w[updated title], %w[updated owner])
          expect(events.last).to contain_exactly(%w[updated title])
        end
      end
    end
  end

  # Which history entries belong to which AI agent run is covered by
  #   spec/services/service/history/group_spec.rb and spec/services/service/ai/agent/run/history_lookup_spec.rb.
  context 'when an AI agent changed the ticket', authenticated_as: :authenticated do
    let(:group)         { create(:group) }
    let(:ticket)        { create(:ticket, group:) }
    let(:authenticated) { create(:agent, groups: [group]) }
    let(:ai_agent)      { create(:ai_agent) }
    let(:variables)     { { ticketId: gql.id(ticket) } }

    let(:query) do
      <<~QUERY
        query ticketHistory($ticketId: ID!) {
          ticketHistory(ticketId: $ticketId) {
            records {
              issuer {
                __typename
              }
              aiAgentExecution {
                statedReason
                analytics {
                  run {
                    id
                  }
                  usage {
                    userHasProvidedFeedback
                  }
                }
              }
            }
          }
        }
      QUERY
    end

    def add_ai_agent_history_entry
      History.add(
        o_id:              ticket.id,
        history_type:      'updated',
        history_object:    'Ticket',
        history_attribute: 'title',
        value_from:        'Old',
        value_to:          'New',
        sourceable:        ai_agent,
        created_by_id:     1,
      )

      History.last
    end

    def create_ai_agent_execution(content: { 'reasoning' => 'The customer reports an outage.', 'title' => 'New' })
      create(:ai_analytics_run, :stated_reason_requested, identifier: 'ai_agent', triggered_by: ai_agent, related_object: ticket, content:, history_ids: [add_ai_agent_history_entry.id])
    end

    def records_of(issuer_type)
      gql.result.data.flat_map { |history_group| history_group['records'] }.select { |record| record['issuer']['__typename'] == issuer_type }
    end

    def ai_agent_executions
      records_of('AIAgent').pluck('aiAgentExecution')
    end

    context 'with an execution that gave a reason' do
      let!(:ai_analytics_run) { create_ai_agent_execution }

      it 'returns the stated reason and the run of the execution, but none for a user', :aggregate_failures do
        gql.execute(query, variables:)

        expect(ai_agent_executions).to eq([
                                            {
                                              'statedReason' => 'The customer reports an outage.',
                                              'analytics'    => { 'run' => { 'id' => gql.id(ai_analytics_run) }, 'usage' => nil },
                                            }
                                          ])
        expect(records_of('User').pluck('aiAgentExecution')).to eq([nil])
      end

      context 'when the user rated the execution' do
        before { create(:ai_analytics_usage, ai_analytics_run:, user: authenticated, rating: false) }

        it 'returns the feedback as provided' do
          gql.execute(query, variables:)

          expect(ai_agent_executions.first.dig('analytics', 'usage')).to eq('userHasProvidedFeedback' => true)
        end
      end

      context 'when only another user rated the execution' do
        before { create(:ai_analytics_usage, ai_analytics_run:, user: create(:agent), rating: true) }

        it 'returns no usage' do
          gql.execute(query, variables:)

          expect(ai_agent_executions.first.dig('analytics', 'usage')).to be_nil
        end
      end

      context 'when the user has no agent access to the ticket' do
        let(:authenticated) { create(:agent_and_customer) }
        let(:ticket)        { create(:ticket, group:, customer: authenticated) }

        it 'returns the history without the execution', :aggregate_failures do
          gql.execute(query, variables:)

          expect(gql.result.payload['errors']).to be_nil
          expect(ai_agent_executions).to eq([nil])
        end
      end
    end

    context 'with an execution that gave no reason' do
      let!(:ai_analytics_run) { create_ai_agent_execution(content: { 'title' => 'New' }) }

      it 'returns the run without a stated reason' do
        gql.execute(query, variables:)

        expect(ai_agent_executions).to eq([
                                            {
                                              'statedReason' => nil,
                                              'analytics'    => { 'run' => { 'id' => gql.id(ai_analytics_run) }, 'usage' => nil },
                                            }
                                          ])
      end
    end

    context 'with a change that belongs to no execution' do
      before { add_ai_agent_history_entry }

      it 'returns no execution' do
        gql.execute(query, variables:)

        expect(ai_agent_executions).to eq([nil])
      end
    end

    context 'with two executions of the same AI agent at the same time' do
      let!(:ai_analytics_runs) { Array.new(2) { create_ai_agent_execution } }

      it 'returns a record for each execution' do
        gql.execute(query, variables:)

        expect(ai_agent_executions.map { |execution| execution.dig('analytics', 'run', 'id') }).to eq(ai_analytics_runs.map { |ai_analytics_run| gql.id(ai_analytics_run) })
      end
    end

    context 'with many executions' do
      def query_count
        queries = []
        subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
          queries << payload[:sql] if payload[:sql].match?(%r{FROM "(ai_analytics_runs|ai_analytics_usages|tickets|groups|groups_users|permissions)"})
        end
        gql.execute(query, variables:)
        queries.size
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber)
      end

      # Both counts follow newly created executions, so the permission caches are in the same state.
      def query_count_after_executions(count)
        count.times { create_ai_agent_execution }

        query_count
      end

      # The first request fills caches that later ones keep.
      before { query_count_after_executions(1) }

      # The runs, their usages and what the access check needs are loaded once for the whole
      #   history. The history entries themselves cost queries per entry, which is not counted here.
      it 'does not need more queries for more executions' do
        expect(query_count_after_executions(1)).to eq(query_count_after_executions(3))
      end
    end
  end
end
