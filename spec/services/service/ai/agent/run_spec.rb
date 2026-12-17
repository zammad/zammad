# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::AI::Agent::Run do
  let(:ai_agent) { create(:ai_agent, definition: agent_definition, action_definition: action_definition) }
  let(:ticket)   { create(:ticket) }
  let(:agent_definition) do
    {
      'role_description'    => 'Test AI Agent',
      'instruction'         => 'Analyze the ticket and provide recommendations',
      'instruction_context' => instruction_context,
      'result_structure'    => result_structure
    }
  end
  let(:instruction_context) do
    {
      'object_attributes' => {}
    }
  end
  let(:result_structure) do
    {
      'state_id'    => 'integer',
      'priority_id' => 'integer',
    }
  end
  let(:action_definition) do
    {
      'mapping' => {
        'ticket.priority_id' => {
          'value' => '#{ai_agent_result.priority_id}' # rubocop:disable Lint/InterpolationCheck
        },
        'ticket.state_id'    => {
          'value' => '#{ai_agent_result.state_id}' # rubocop:disable Lint/InterpolationCheck
        }
      }
    }
  end
  let(:ai_provider) { 'open_ai' }

  before do
    if ai_provider.present?
      setup_ai_provider(ai_provider, token: ENV['OPEN_AI_TOKEN'])
    else
      unset_ai_provider
    end
  end

  describe '#execute' do
    subject(:service_result) { described_class.execute(ai_agent: ai_agent, ticket: ticket) }

    context 'when AI service returns a successful result' do
      let(:ai_result_content) do
        {
          'state_id'    => Ticket::State.lookup(name: 'open').id,
          'priority_id' => Ticket::Priority.lookup(name: '3 high').id,
        }
      end
      let(:ai_result) do
        Service::AI::Feature::Result[
          content:       ai_result_content,
          stored_result: nil,
          fresh:         true
        ]
      end

      before do
        allow_any_instance_of(Service::AI::Feature::AIAgent).to receive(:execute).and_return(ai_result)
      end

      it 'executes the AI agent service and applies changes to the ticket based on AI result' do
        expect { service_result }
          .to change { ticket.reload.priority.name }.to('3 high')
          .and change { ticket.reload.state.name }.to('open')
      end

      it 'dispatches triggers after applying changes' do
        create(:trigger,
               condition: { 'ticket.priority_id' => { 'operator' => 'is', 'value' => Ticket::Priority.lookup(name: '3 high').id.to_s } },
               perform:   { 'ticket.tags' => { 'operator' => 'add', 'value' => 'ai-trigger-fired' } })

        service_result

        expect(ticket.reload.tag_list).to include('ai-trigger-fired')
      end

      it 'does not create notifications after applying changes', performs_jobs: true do
        agent = create(:agent, :preferencable, notification_group_ids: [ticket.group_id], groups: [ticket.group])

        service_result
        perform_enqueued_jobs

        expect(OnlineNotification.where(o_id: ticket.id, user_id: agent.id)).to be_empty
      end

      context 'when AI result contains a stated reason' do
        let(:ai_result_content) do
          {
            'state_id'    => Ticket::State.lookup(name: 'open').id,
            'priority_id' => Ticket::Priority.lookup(name: '3 high').id,
            'reasoning'   => 'The customer reports an outage.',
          }
        end

        it 'applies changes to the ticket based on AI result' do
          expect { service_result }
            .to change { ticket.reload.priority.name }.to('3 high')
            .and change { ticket.reload.state.name }.to('open')
        end
      end

      context 'when AI result belongs to an analytics run' do
        let(:ai_analytics_run) { create(:ai_analytics_run, identifier: 'ai_agent', triggered_by: ai_agent, related_object: ticket) }
        let(:ai_result) do
          Service::AI::Feature::Result[
            content:          ai_result_content,
            stored_result:    nil,
            fresh:            true,
            ai_analytics_run:
          ]
        end
        let(:written_histories) { History.where(id: ai_analytics_run.reload.history_ids) }

        it 'stores the history entries of the attribute changes on the run', :aggregate_failures do
          service_result

          expect(written_histories.map { |history| history.history_attribute.name }).to contain_exactly('priority', 'state')
          expect(written_histories.map(&:sourceable)).to all(eq(ai_agent))
        end

        context 'when the AI agent changes tags' do
          let(:action_definition) do
            {
              'mapping' => {
                'ticket.tags' => { 'operator' => 'add', 'value' => 'billing, urgent' },
              }
            }
          end

          it 'stores the history entries of the tags on the run', :aggregate_failures do
            service_result

            expect(written_histories.map { |history| history.history_attribute.name }).to eq(%w[tag tag])
            expect(written_histories.map(&:value_to)).to contain_exactly('billing', 'urgent')
          end
        end

        context 'when the AI agent replaces tags' do
          let(:action_definition) do
            {
              'mapping' => {
                'ticket.tags' => { 'operator' => 'replace', 'value' => 'billing' },
              }
            }
          end

          before { ticket.tag_add('old', 1) }

          it 'stores the history entries of the added and the removed tag on the run' do
            service_result

            expect(written_histories.map { |history| [history.history_type.name, history.value_to] }).to contain_exactly(%w[added billing], %w[removed old])
          end
        end

        context 'when the AI agent adds a checklist from a template', current_user_id: 1 do
          let(:checklist_template) { create(:checklist_template) }
          let(:action_definition) do
            {
              'mapping' => {
                'checklist.add_from_template' => { 'checklist_template_id' => checklist_template.id },
              }
            }
          end

          it 'stores the history entries of the checklist on the run' do
            service_result

            expect(written_histories.map(&:sourceable)).to be_present.and all(eq(ai_agent))
          end
        end

        context 'when a later change fails' do
          let(:action_definition) do
            {
              'mapping' => {
                'ticket.tags'     => { 'operator' => 'add', 'value' => 'billing' },
                'ticket.state_id' => { 'value' => '0' },
              }
            }
          end

          it 'stores the history entries written before the failure on the run', :aggregate_failures do
            expect { service_result }.to raise_error(Service::AI::Agent::Run::PermanentError)

            expect(written_histories.map(&:value_to)).to eq(['billing'])
          end
        end

        context 'when the AI agent subscribes a user', current_user_id: 1 do
          let(:agent) { create(:agent, groups: [ticket.group]) }
          let(:action_definition) do
            {
              'mapping' => {
                'ticket.subscribe' => { 'pre_condition' => 'specific', 'value' => agent.id },
              }
            }
          end

          it 'stores the history entry of the mention on the run' do
            service_result

            expect(written_histories.map { |history| history.history_object.name }).to eq(['Mention'])
          end
        end

        context 'when the AI agent adds a note' do
          let(:action_definition) do
            {
              'mapping' => {
                'article.note' => { 'subject' => 'Summary', 'body' => 'The customer reports an outage.', 'internal' => 'true' },
              }
            }
          end

          it 'adds the note and stores its history entry on the run', :aggregate_failures do
            service_result

            expect(ticket.articles.reload.last).to have_attributes(subject: 'Summary', body: 'The customer reports an outage.', internal: true)
            expect(written_histories.map { |history| [history.history_object.name, history.history_type.name] }).to eq([%w[Ticket::Article created]])
          end
        end

        context 'when the execution changes nothing' do
          let(:ai_result_content) do
            {
              'state_id'    => ticket.state_id,
              'priority_id' => ticket.priority_id,
            }
          end

          it 'stores no history entries on the run' do
            service_result

            expect(ai_analytics_run.reload.context).not_to include('history_ids')
          end
        end

        context 'when others change the ticket as well' do
          let(:other_ai_agent)         { create(:ai_agent, definition: agent_definition, action_definition: { 'mapping' => { 'ticket.tags' => { 'operator' => 'add', 'value' => 'other' } } }) }
          let(:other_ai_analytics_run) { create(:ai_analytics_run, identifier: 'ai_agent', triggered_by: other_ai_agent, related_object: ticket) }
          let(:other_ai_result) do
            Service::AI::Feature::Result[
              content:          ai_result_content,
              stored_result:    nil,
              fresh:            true,
              ai_analytics_run: other_ai_analytics_run
            ]
          end

          before do
            ticket.update!(title: 'Changed by a user')

            allow_any_instance_of(Service::AI::Feature::AIAgent).to receive(:execute).and_return(other_ai_result)
            described_class.execute(ai_agent: other_ai_agent, ticket: ticket)
            allow_any_instance_of(Service::AI::Feature::AIAgent).to receive(:execute).and_return(ai_result)
          end

          it 'stores only its own history entries on each run', :aggregate_failures do
            service_result

            expect(written_histories.map { |history| history.history_attribute.name }).to contain_exactly('priority', 'state')
            expect(History.where(id: other_ai_analytics_run.reload.history_ids).map(&:value_to)).to eq(['other'])
          end
        end
      end

      context 'when AI result content does not match result structure' do
        let(:ai_result_content) { 'unexpected string content' }

        it 'raises a TemporaryError to retry the job' do
          expect { service_result }
            .to raise_error(Service::AI::Agent::Run::TemporaryError, 'AI agent result content does not match expected result structure.')
        end
      end

      context 'when no result structure is present' do
        let(:result_structure) { nil }
        let(:action_definition) do
          {
            'mapping' => {
              'ticket.priority_id' => {
                'value' => '#{ai_agent_result.content}' # rubocop:disable Lint/InterpolationCheck
              },
            }
          }
        end
        let(:ai_result_content) { { 'content' => Ticket::Priority.lookup(name: '3 high').id.to_s, 'reasoning' => 'The customer reports an outage.' } }

        it 'executes the AI agent service and applies changes to the ticket based on AI result' do
          expect { service_result }.to change { ticket.reload.priority.name }.to('3 high')
        end

        context 'when AI result is a plain text' do
          let(:ai_result_content) { Ticket::Priority.lookup(name: '3 high').id.to_s }

          it 'raises a TemporaryError to retry the job' do
            expect { service_result }
              .to raise_error(Service::AI::Agent::Run::TemporaryError, 'AI agent result content does not match expected result structure.')
          end
        end

        context 'when AI result contains a template placeholder' do
          let(:action_definition) do
            {
              'mapping' => {
                'ticket.title' => {
                  'value' => '#{ai_agent_result.content}' # rubocop:disable Lint/InterpolationCheck
                },
              }
            }
          end
          let(:ai_result_content) { { 'content' => 'Login issue #{config.fqdn}' } } # rubocop:disable Lint/InterpolationCheck

          it 'keeps the placeholder as literal text' do
            expect { service_result }.to change { ticket.reload.title }.to('Login issue #{config.fqdn}') # rubocop:disable Lint/InterpolationCheck
          end
        end
      end

      context 'when AI result contains template placeholders' do
        let(:result_structure) { { 'title' => 'string' } }
        let(:action_definition) do
          {
            'mapping' => {
              'ticket.title' => {
                'value' => 'AI: #{ai_agent_result.title}' # rubocop:disable Lint/InterpolationCheck
              },
            }
          }
        end
        let(:ai_result_content) { { 'title' => title } }

        context 'with a config placeholder' do
          let(:title) { 'Login issue #{config.fqdn}' } # rubocop:disable Lint/InterpolationCheck

          it 'keeps the placeholder as literal text' do
            service_result

            expect(ticket.reload.title).to eq('AI: Login issue #{config.fqdn}') # rubocop:disable Lint/InterpolationCheck
          end
        end

        context 'with an already escaped placeholder' do
          let(:title) { 'Login issue \#{config.fqdn}' }

          it 'does not render the placeholder' do
            service_result

            expect(ticket.reload.title).to eq('AI: Login issue \#{config.fqdn}')
          end
        end

        context 'with an ERB tag' do
          let(:title) { 'Login issue <%= Setting.get("fqdn") %>' }

          it 'keeps the tag as literal text' do
            service_result

            expect(ticket.reload.title).to eq('AI: Login issue <%= Setting.get("fqdn") %>')
          end
        end
      end

      context 'when conditions are present in action_definition' do
        let(:result_structure) do
          {
            'state_id'         => 'integer',
            'priority_id'      => 'integer',
            'is_real_question' => 'boolean'
          }
        end
        let(:action_definition) do
          {
            'mapping'    => {
              'ticket.priority_id' => {
                'value' => '#{ai_agent_result.priority_id}' # rubocop:disable Lint/InterpolationCheck
              }
            },
            'conditions' => [
              {
                'condition' => {
                  'is_real_question' => false
                },
                'mapping'   => {
                  'ticket.state_id' => {
                    'value' => '#{ai_agent_result.state_id}' # rubocop:disable Lint/InterpolationCheck
                  }
                }
              }
            ]
          }
        end
        let(:ai_result_content) do
          {
            'priority_id'      => Ticket::Priority.lookup(name: '3 high').id,
            'state_id'         => Ticket::State.lookup(name: 'closed').id,
            'is_real_question' => false
          }
        end

        it 'applies base mapping and condition mapping when condition matches' do
          expect { service_result }
            .to change { ticket.reload.priority.name }.to('3 high')
            .and change { ticket.reload.state.name }.to('closed')
        end

        context 'when condition does not match' do
          let(:ai_result_content) do
            {
              'priority_id'      => Ticket::Priority.lookup(name: '3 high').id,
              'state_id'         => Ticket::State.lookup(name: 'closed').id,
              'is_real_question' => true
            }
          end

          it 'applies only base mapping when condition does not match' do
            expect { service_result }
              .to change { ticket.reload.priority.name }.to('3 high')
              .and not_change { ticket.reload.state.name }
          end
        end
      end
    end

    context 'when AI agent has an agent_type' do
      let(:ai_agent) { create(:ai_agent, agent_type: 'TicketGroupDispatcher', definition: agent_definition, action_definition: action_definition) }
      let(:agent_definition) do
        {
          'instruction_context' => {
            'object_attributes' => {
              'group_id' => { Group.first.id.to_s => 'Primary support group for general inquiries' }
            }
          }
        }
      end
      let(:action_definition) do
        {
          'mapping' => {
            'ticket.group_id' => {
              'value' => '#{ai_agent_result.group_id}' # rubocop:disable Lint/InterpolationCheck
            }
          }
        }
      end
      let(:ai_result_content) do
        {
          'group_id' => Group.first.id,
        }
      end
      let(:ai_result) do
        Service::AI::Feature::Result[
          content:       ai_result_content,
          stored_result: nil,
          fresh:         true
        ]
      end

      before do
        allow_any_instance_of(Service::AI::Feature::AIAgent).to receive(:execute).and_return(ai_result)
      end

      it 'executes with merged definitions from agent type and database' do
        expect { service_result }
          .to change { ticket.reload.group.name }.to(Group.first.name)
      end

      it 'uses merged role description from agent type and database' do
        # Spy on the AI service to verify it receives the merged definition
        ai_service_spy = instance_double(Service::AI::Feature::AIAgent)
        allow(Service::AI::Feature::AIAgent).to receive(:new).and_return(ai_service_spy)
        allow(ai_service_spy).to receive(:execute).and_return(ai_result)

        service_result

        # Verify that the AI service was called with the merged definition
        expect(Service::AI::Feature::AIAgent).to have_received(:new).with(
          hash_including(
            context_data: hash_including(
              role_description: 'You are a ticket routing specialist who analyzes ticket content and assigns tickets to the most appropriate group based on the topic and context.'
            )
          )
        )
      end
    end

    context 'when AI agent has TicketCategorizer agent_type', db_strategy: :reset do
      let(:ai_agent)             { create(:ai_agent, agent_type: 'TicketCategorizer', definition: agent_definition, type_enrichment_data: type_enrichment_data) }
      let(:type_enrichment_data) { { 'category' => 'custom_category', 'multiple' => false } }
      let(:agent_definition) do
        {
          'instruction_context' => {
            'object_attributes' => {
              'placeholder.category' => {
                'technical_support' => 'Technical issues and troubleshooting',
                'billing'           => 'Payment and billing related questions',
                'feature_request'   => 'Requests for new features or improvements',
                'bug_report'        => 'Reports of software bugs or issues'
              }
            }
          }
        }
      end
      let(:ai_result_content) do
        {
          'custom_category' => 'technical_support',
        }
      end
      let(:ai_result) do
        Service::AI::Feature::Result[
          content:       ai_result_content,
          stored_result: nil,
          fresh:         true
        ]
      end

      before do
        # Create the custom category attribute
        create(:object_manager_attribute_select, object_name: 'Ticket', name: 'custom_category', display: 'Custom Category', data_option_options: { 'technical_support' => 'Technical support', 'billing' => 'Billing', 'feature_request' => 'Feature request', 'bug_report' => 'Bug report' })
        ObjectManager::Attribute.migration_execute

        allow_any_instance_of(Service::AI::Feature::AIAgent).to receive(:execute).and_return(ai_result)
      end

      it 'executes with placeholder replacement and applies categorization' do
        expect { service_result }
          .to change { ticket.reload.custom_category }.from('').to('technical_support')
      end

      it 'passes categories to AI service middleware' do
        # Spy on the AI service to verify it receives the categories
        ai_service_spy = instance_double(Service::AI::Feature::AIAgent)
        allow(Service::AI::Feature::AIAgent).to receive(:new).and_return(ai_service_spy)
        allow(ai_service_spy).to receive(:execute).and_return(ai_result)

        service_result

        # Verify that the AI service was called with the categories in the context
        expect(Service::AI::Feature::AIAgent).to have_received(:new).with(
          hash_including(
            context_data: hash_including(
              instruction_context: {
                object_attributes: {
                  'custom_category' => {
                    label: 'Custom Category',
                    items: array_including(
                      {
                        value:       'technical_support',
                        label:       'Technical support',
                        description: 'Technical issues and troubleshooting'
                      },
                      {
                        value:       'billing',
                        label:       'Billing',
                        description: 'Payment and billing related questions'
                      },
                      {
                        value:       'feature_request',
                        label:       'Feature request',
                        description: 'Requests for new features or improvements'
                      },
                      {
                        value:       'bug_report',
                        label:       'Bug report',
                        description: 'Reports of software bugs or issues'
                      }
                    )
                  }
                }
              }
            )
          )
        )
      end
    end

    context 'when AI agent has TicketTagger agent_type' do
      let(:ai_agent) { create(:ai_agent, agent_type: 'TicketTagger', type_enrichment_data: type_enrichment_data, definition: {}, action_definition: {}) }
      let(:type_enrichment_data) { { 'tag_operator' => 'add', 'tagging_principles' => 'Use short tags.' } }
      let(:ai_result_content) do
        {
          'tags' => %w[billing urgent],
        }
      end
      let(:ai_result) do
        Service::AI::Feature::Result[
          content:       ai_result_content,
          stored_result: nil,
          fresh:         true
        ]
      end

      before do
        allow_any_instance_of(Service::AI::Feature::AIAgent).to receive(:execute).and_return(ai_result)
      end

      it 'applies array tags from the AI result' do
        service_result

        expect(ticket.reload.tag_list).to contain_exactly('billing', 'urgent')
      end

      it 'embeds configured guidelines into the instruction sent to the model' do
        ai_service_spy = instance_double(Service::AI::Feature::AIAgent)
        allow(Service::AI::Feature::AIAgent).to receive(:new).and_return(ai_service_spy)
        allow(ai_service_spy).to receive(:execute).and_return(ai_result)

        service_result

        expect(Service::AI::Feature::AIAgent).to have_received(:new).with(
          hash_including(
            context_data: hash_including(
              instruction: include('Use short tags.'),
            )
          )
        )
      end

      context 'when preconditions are not met (max_tags reached)' do
        let(:type_enrichment_data) { { 'number_of_tags' => 1, 'tag_operator' => 'fill' } }

        before do
          ticket.tag_add('existing', 1)
          allow(Service::AI::Feature::AIAgent).to receive(:new)
        end

        it 'skips the LLM call without raising an error', :aggregate_failures do
          expect { service_result }.not_to raise_error
          expect(Service::AI::Feature::AIAgent).not_to have_received(:new)
        end
      end
    end

    context 'when AI agent handles multiselect field', db_strategy: :reset do
      let(:instruction_context) do
        {
          'object_attributes' => {
            'custom_multiselect' => {
              'key_1' => 'Option 1',
              'key_2' => 'Option 2',
              'key_3' => 'Option 3'
            }
          }
        }
      end
      let(:result_structure) do
        {
          'custom_multiselect' => '[array]'
        }
      end
      let(:action_definition) do
        {
          'mapping' => {
            'ticket.custom_multiselect' => {
              'value' => '#{ai_agent_result.custom_multiselect}' # rubocop:disable Lint/InterpolationCheck
            }
          }
        }
      end
      let(:ai_result_content) do
        {
          'custom_multiselect' => %w[key_1 key_3]
        }
      end
      let(:ai_result) do
        Service::AI::Feature::Result[
          content:       ai_result_content,
          stored_result: nil,
          fresh:         true
        ]
      end

      before do
        # Create the multiselect attribute
        create(:object_manager_attribute_multiselect, object_name: 'Ticket', name: 'custom_multiselect')
        ObjectManager::Attribute.migration_execute

        allow_any_instance_of(Service::AI::Feature::AIAgent).to receive(:execute).and_return(ai_result)
      end

      it 'executes the AI agent service and applies multiple values to the multiselect field' do
        expect { service_result }
          .to change { ticket.reload.custom_multiselect }.from([]).to(%w[key_1 key_3])
      end

      context 'when AI returns invalid options for multiselect field', application_handle: 'ai_agent_execution' do
        let(:ai_result_content) do
          {
            'custom_multiselect' => %w[key_1 invalid_key]
          }
        end

        it 'raises a PermanentError' do
          expect { service_result }.to raise_error(Service::AI::Agent::Run::PermanentError, %r{Custom multiselect contains invalid option: invalid_key})
        end
      end
    end

    context 'when AI service raises an exception' do
      before do
        allow_any_instance_of(Service::AI::Feature::AIAgent).to receive(:execute).and_raise(AI::Provider::OutputFormatError, 'AI service error')
      end

      it 'raises the exception' do
        expect { service_result }.to raise_error(Service::AI::Agent::Run::PermanentError, 'AI service error')
      end

      context 'when AI service raises an response error' do
        before do
          allow_any_instance_of(Service::AI::Feature::AIAgent).to receive(:execute).and_raise(AI::Provider::ResponseError, 'AI service error')
        end

        it 'raises the exception' do
          expect { service_result }.to raise_error(Service::AI::Agent::Run::TemporaryError, 'AI service error')
        end
      end

      context 'when AI provider is not configured' do
        let(:ai_provider) { nil }

        it 'raises the exception' do
          expect { service_result }.to raise_error(Service::CheckFeatureEnabled::FeatureDisabledError, 'AI provider is not configured.')
        end
      end
    end
  end
end
