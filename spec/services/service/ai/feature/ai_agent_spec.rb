# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::AI::Feature::AIAgent, :aggregate_failures do
  subject(:ai_service) { described_class.new(context_data:) }

  let(:ai_agent) { create(:ai_agent) }
  let(:ticket)   { create(:ticket, title: 'Test Ticket', group: group, priority: priority) }
  let(:group)    { create(:group, name: 'Support Team') }
  let(:priority) { Ticket::Priority.lookup(name: '2 normal') }
  let(:context_data) do
    {
      ai_agent:            ai_agent,
      ticket:              ticket,
      role_description:    'Test AI Agent',
      instruction:         'Analyze the ticket and provide recommendations',
      instruction_context: {
        object_attributes: {
          'priority_id' => {
            label: 'Priority',
            items: [
              { value: 1, label: '1 low', description: 'Low priority' },
              { value: 2, label: '2 normal', description: 'Normal priority' },
              { value: 3, label: '3 high', description: 'High priority' }
            ]
          }
        }
      },
      entity_context:      {
        object_attributes: {
          'title'       => {
            value: 'Test Ticket'
          },
          'group_id'    => {
            value: group.id,
            label: 'Support Team'
          },
          'priority_id' => {
            value: priority.id,
            label: '2 normal'
          }
        }
      },
      result_structure:    {
        'state_id'    => 'integer',
        'priority_id' => 'integer'
      }
    }
  end
  let(:mock_provider)  { instance_spy(AI::Provider::OpenAI) }
  let(:mock_result)    { { 'state_id' => 1, 'priority_id' => 2 } }

  before do
    setup_ai_provider('open_ai')

    # Mock the provider to avoid real API calls
    allow(AI::Provider::OpenAI).to receive(:new).and_return(mock_provider)
    allow(mock_provider).to receive(:ask).and_return(mock_result)
  end

  it 'calls the provider with the expected prompts' do
    result = ai_service.execute

    expect(mock_provider).to have_received(:ask) do |args|
      expect(args[:prompt_system]).to be_present
      expect(args[:prompt_user]).to be_present
      expect(args[:prompt_system]).to include('Test AI Agent')
      expect(args[:prompt_system]).to include('Analyze the ticket and provide recommendations')

      # Check for the complete XML structure for priority_id (with extra newlines from ERB)
      expect(args[:prompt_system]).to include(<<~XML.strip)
        The available options from "Priority" are defined inside the XML format:
        <priority_id>
          <option>
            <value>1</value>
            <label>1 low</label>
            <description>Low priority</description>
          </option>
          <option>
            <value>2</value>
            <label>2 normal</label>
            <description>Normal priority</description>
          </option>
          <option>
            <value>3</value>
            <label>3 high</label>
            <description>High priority</description>
          </option>
        </priority_id>
      XML

      # Check for the complete JSON response structure (pretty-printed JSON format)
      expect(args[:prompt_system]).to include(<<~JSON.strip)
        Reply with a plain JSON object only. Do not wrap the response in code fences, markdown, or any additional formatting. Do not include ```json or ``` in the output.

        {
          "reasoning": "string",
          "state_id": "integer",
          "priority_id": "integer"
        }

        Explain your answer only in the "reasoning" field:
      JSON

      # Check for entity context in the user prompt
      expect(args[:prompt_user]).to include('<ticket>')
      expect(args[:prompt_user]).to include(<<~XML.strip)
        <title>
            <value>Test Ticket</value>
          </title>
          <group_id>
            <label>Support Team</label>
            <value>#{group.id}</value>
          </group_id>
          <priority_id>
            <label>2 normal</label>
            <value>#{priority.id}</value>
          </priority_id>
      XML
      expect(args[:prompt_user]).to include('</ticket>')
    end

    expect(result.content).to include('state_id' => 1, 'priority_id' => 2)
  end

  it 'stores the ticket as related_object on the analytics run' do
    expect { ai_service.execute }
      .to change(AI::Analytics::Run, :count).by(1)

    expect(AI::Analytics::Run.last.related_object).to eq(ticket)
  end

  context 'when the result contains a stated reason' do
    let(:mock_result) { { 'state_id' => 1, 'priority_id' => 2, 'reasoning' => 'The customer reports an outage.' } }

    it 'stores the reason on the analytics run', :aggregate_failures do
      ai_service.execute

      expect(AI::Analytics::Run.last.stated_reason).to eq('The customer reports an outage.')
      expect(AI::Analytics::Run.last.context).to include('stated_reason_requested' => true)
    end
  end

  context 'when the result structure declares a reasoning key of its own as text' do
    let(:context_data) do
      super().merge(instruction: 'Return the routing code in reasoning.', result_structure: { 'state_id' => 'integer', 'reasoning' => 'string' })
    end
    let(:mock_result) { { 'state_id' => 1, 'reasoning' => 'BILLING' } }

    it 'keeps the value for the mapping and does not take it for a reason', :aggregate_failures do
      result = ai_service.execute

      expect(mock_provider).to have_received(:ask) do |args|
        expect(args[:prompt_system]).not_to include('Explain your answer')
      end
      expect(result.content).to include('reasoning' => 'BILLING')
      expect(AI::Analytics::Run.last.stated_reason).to be_nil
      expect(AI::Analytics::Run.last.context).to include('stated_reason_requested' => false)
    end
  end

  context 'when the result structure declares a reasoning key itself' do
    let(:context_data) { super().merge(result_structure: { 'state_id' => 'integer', 'reasoning' => 'boolean' }) }

    it 'keeps the declared key and does not ask for a reason in it', :aggregate_failures do
      ai_service.execute

      expect(mock_provider).to have_received(:ask) do |args|
        expect(args[:prompt_system]).to include(<<~JSON.strip)
          {
            "state_id": "integer",
            "reasoning": "boolean"
          }
        JSON
        expect(args[:prompt_system]).not_to include('Explain your answer')
      end
    end

    context 'when the AI agent answers with the declared key' do
      let(:mock_result) { { 'state_id' => 1, 'reasoning' => true } }

      it 'keeps the answer and stores no reason', :aggregate_failures do
        result = ai_service.execute

        expect(result.content).to include('reasoning' => true)
        expect(AI::Analytics::Run.last.stated_reason).to be_nil
      end
    end
  end

  context 'when instruction_context options have no description' do
    let(:context_data) do
      {
        ai_agent:            ai_agent,
        ticket:              ticket,
        role_description:    'Test AI Agent',
        instruction:         'Analyze the ticket',
        instruction_context: {
          object_attributes: {
            'priority_id' => {
              label: 'Priority',
              items: [
                { value: 1, label: '1 low' },
                { value: 2, label: '2 normal' },
              ]
            }
          }
        },
        entity_context:      {
          object_attributes: {
            'title' => { value: 'Test Ticket' }
          }
        },
        result_structure:    {
          'state_id' => 'integer'
        }
      }
    end

    it 'omits description tags from the prompt' do
      ai_service.execute

      expect(mock_provider).to have_received(:ask) do |args|
        expect(args[:prompt_system]).to include('<label>1 low</label>')
        expect(args[:prompt_system]).not_to include('<description>')
      end
    end
  end

  context 'when entity_context has object_attributes with only values (no labels)' do
    let(:context_data) do
      {
        ai_agent:            ai_agent,
        ticket:              ticket,
        role_description:    'Test AI Agent',
        instruction:         'Analyze the ticket and provide recommendations',
        instruction_context: {
          object_attributes: {}
        },
        entity_context:      {
          object_attributes: {
            'title' => {
              value: 'Test Ticket'
            }
          }
        },
        result_structure:    {
          'state_id' => 'integer'
        }
      }
    end

    it 'includes only value without label in the prompt' do
      result = ai_service.execute

      expect(mock_provider).to have_received(:ask) do |args|
        expect(args[:prompt_user]).to include(<<~XML.strip)
          <ticket>
            <title>
              <value>Test Ticket</value>
            </title>
        XML
      end

      expect(result.content).to include('state_id' => 1)
    end
  end

  context 'when entity_context has tags' do
    let(:context_data) do
      {
        ai_agent:            ai_agent,
        ticket:              ticket,
        role_description:    'Test AI Agent',
        instruction:         'Analyze the ticket and provide recommendations',
        instruction_context: {
          object_attributes: {},
          tags:              %w[urgent billing vip]
        },
        entity_context:      {
          object_attributes: {
            'title' => {
              value: 'Test Ticket'
            }
          },
          tags:              %w[urgent billing vip]
        },
        result_structure:    {
          'state_id' => 'integer'
        }
      }
    end

    it 'includes tags in the user prompt' do
      ai_service.execute

      expect(mock_provider).to have_received(:ask) do |args|
        expect(args[:prompt_user]).to include(<<~XML.strip)
          <tags>
              <tag>urgent</tag>
              <tag>billing</tag>
              <tag>vip</tag>
            </tags>
        XML
      end
    end

    it 'includes tags in the system prompt' do
      ai_service.execute

      expect(mock_provider).to have_received(:ask) do |args|
        expect(args[:prompt_system]).to include('The already available "Tags" are defined inside the XML format:')
        expect(args[:prompt_system]).to include(<<~XML.strip)
          <tags>
              <tag>urgent</tag>
              <tag>billing</tag>
              <tag>vip</tag>
            </tags>
        XML
      end
    end
  end

  context 'when only instruction_context has tags (e.g. tag replace mode)' do
    let(:context_data) do
      {
        ai_agent:            ai_agent,
        ticket:              ticket,
        role_description:    'Test AI Agent',
        instruction:         'Analyze the ticket and provide recommendations',
        instruction_context: {
          object_attributes: {},
          tags:              %w[urgent billing vip]
        },
        entity_context:      {
          object_attributes: {
            'title' => {
              value: 'Test Ticket'
            }
          }
        },
        result_structure:    {
          'state_id' => 'integer'
        }
      }
    end

    it 'still renders the available tags in the system prompt' do
      ai_service.execute

      expect(mock_provider).to have_received(:ask) do |args|
        expect(args[:prompt_system]).to include('The already available "Tags" are defined inside the XML format:')
        expect(args[:prompt_system]).to include(<<~XML.strip)
          <tags>
              <tag>urgent</tag>
              <tag>billing</tag>
              <tag>vip</tag>
            </tags>
        XML
        expect(args[:prompt_user]).not_to include('<tags>')
      end
    end
  end

  context 'when entity_context has no tags' do
    let(:context_data) do
      {
        ai_agent:            ai_agent,
        ticket:              ticket,
        role_description:    'Test AI Agent',
        instruction:         'Analyze the ticket',
        instruction_context: {
          object_attributes: {}
        },
        entity_context:      {
          object_attributes: {
            'title' => {
              value: 'Test Ticket'
            }
          },
        },
        result_structure:    {
          'state_id' => 'integer'
        }
      }
    end

    it 'does not include tags in the user prompt' do
      ai_service.execute

      expect(mock_provider).to have_received(:ask) do |args|
        expect(args[:prompt_user]).not_to include('<tags>')
      end
    end

    it 'does not include tags in the system prompt' do
      ai_service.execute

      expect(mock_provider).to have_received(:ask) do |args|
        expect(args[:prompt_system]).not_to include('<tags>')
      end
    end
  end

  context 'when entity_context has articles setting' do
    let(:articles) { create_list(:ticket_article, 3, ticket: ticket) }

    before do
      articles
    end

    context 'when articles is set to "all"' do
      let(:context_data) do
        {
          ai_agent:            ai_agent,
          ticket:              ticket,
          role_description:    'Test AI Agent',
          instruction:         'Analyze the ticket and provide recommendations',
          instruction_context: {
            object_attributes: {}
          },
          entity_context:      {
            object_attributes: {
              'title' => {
                value: 'Test Ticket'
              }
            },
            articles:          articles.map do |article|
              {
                article:        article,
                processed_body: article.body_as_text
              }
            end
          },
          result_structure:    {
            'state_id' => 'integer'
          }
        }
      end

      it 'includes all articles in the prompt' do
        result = ai_service.execute

        expect(mock_provider).to have_received(:ask) do |args|
          # Should include all 3 articles with their content
          expect(args[:prompt_user].scan('<article>').count).to eq(3)
          articles.each do |article|
            expect(args[:prompt_user]).to include(article.body_as_text)
          end
        end

        expect(result.content).to include('state_id' => 1)
      end
    end

    context 'when articles is set to "last"' do
      let(:context_data) do
        {
          ai_agent:            ai_agent,
          ticket:              ticket,
          role_description:    'Test AI Agent',
          instruction:         'Analyze the ticket and provide recommendations',
          instruction_context: {
            object_attributes: {}
          },
          entity_context:      {
            object_attributes: {
              'title' => {
                value: 'Test Ticket'
              }
            },
            articles:          [{
              article:        articles.last,
              processed_body: articles.last.body_as_text
            }]
          },
          result_structure:    {
            'state_id' => 'integer'
          }
        }
      end

      it 'includes only the last article in the prompt' do
        result = ai_service.execute

        expect(mock_provider).to have_received(:ask) do |args|
          # Should include only 1 article (the last one)
          expect(args[:prompt_user]).to include('<article>')
          expect(args[:prompt_user].scan('<article>').count).to eq(1)
        end

        expect(result.content).to include('state_id' => 1)
      end
    end

    context 'when articles is set to "last" and context_data has article' do
      let(:specific_article) { articles.first }
      let(:context_data) do
        {
          ai_agent:            ai_agent,
          ticket:              ticket,
          article:             specific_article,
          role_description:    'Test AI Agent',
          instruction:         'Analyze the ticket and provide recommendations',
          instruction_context: {
            object_attributes: {}
          },
          entity_context:      {
            object_attributes: {
              'title' => {
                value: 'Test Ticket'
              }
            },
            articles:          [{
              article:        specific_article,
              processed_body: specific_article.body_as_text
            }]
          },
          result_structure:    {
            'state_id' => 'integer'
          }
        }
      end

      it 'includes only the specific article from context_data in the prompt' do
        result = ai_service.execute

        expect(mock_provider).to have_received(:ask) do |args|
          # Should include only 1 article (the specific one from context_data)
          expect(args[:prompt_user]).to include('<article>')
          expect(args[:prompt_user].scan('<article>').count).to eq(1)
          # Should include the specific article's content
          expect(args[:prompt_user]).to include(specific_article.body_as_text)
        end

        expect(result.content).to include('state_id' => 1)
      end
    end
  end
end
