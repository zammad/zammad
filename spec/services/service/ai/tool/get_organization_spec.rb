# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'services/service/ai/tool/field_scope_examples'

RSpec.describe Service::AI::Tool::GetOrganization, :aggregate_failures do
  let(:group)        { create(:group) }
  let(:agent)        { create(:agent, groups: [group]) }
  let(:organization) { create(:organization, name: 'Example Corp', vip: true, domain: 'example.com', domain_assignment: true, sharing_mode: 'everyone', note: 'Contract until 2027.') }
  let(:token)        { create(:token, user: agent, preferences: { permission: %w[ticket.agent] }) }
  let!(:anna)        { create(:customer, firstname: 'Anna', lastname: 'Example', email: 'anna@example.com', organization:, vip: true) }
  let!(:ben)         { create(:customer, firstname: 'Ben', lastname: 'Example', email: 'ben@example.com', organization: create(:organization), organizations: [organization], active: false) }

  def call(arguments, token: self.token)
    Service::MCPServer::CallTool.execute(tool: described_class, arguments:, user: agent, token:).to_h
  end

  def perform(arguments, token: self.token)
    tool_call = AI::Provider::Completion::ToolCall.new(id: 'call_1', name: described_class.tool_name, arguments:)

    Service::AI::Tool::Runtime::PerformCall.execute(user: agent, tool_call:, surface: :mcp, token:)
  end

  before do
    Setting.set('http_type', 'https')
    Setting.set('fqdn', 'support.example.com')
  end

  it 'is offered to an agent in the harness and over MCP, and to no customer\'s token' do
    customer_token = create(:token, user: anna, preferences: { permission: %w[ticket.agent ticket.customer] })

    expect(Service::AI::Tool::Runtime::Router.offered_tools(surface: :harness, user: agent, audience: AI::Harness::Audience::HUMAN_AGENTS)).to include(described_class)
    expect(Service::AI::Tool::Runtime::Router.offered_tools(user: agent, surface: :mcp, token:)).to include(described_class)
    expect(Service::AI::Tool::Runtime::Router.offered_tools(user: anna, surface: :mcp, token: customer_token)).not_to include(described_class)
  end

  it 'reads the organization with its domain, its record and its members, those of a secondary organization included' do
    base = 'https://support.example.com/#'

    expect(call({ organization_id: organization.id })[:structuredContent]).to eq(
      'organization' => {
        'type'              => 'Organization',
        'id'                => organization.id,
        'name'              => 'Example Corp',
        'domain'            => 'example.com',
        'domain_assignment' => true,
        'member_count'      => 2,
        'members'           => [
          { 'type' => 'User', 'id' => anna.id, 'name' => 'Anna Example', 'email' => 'anna@example.com', 'vip' => true, 'url' => "#{base}user/profile/#{anna.id}" },
          { 'type' => 'User', 'id' => ben.id, 'name' => 'Ben Example', 'email' => 'ben@example.com', 'active' => false, 'url' => "#{base}user/profile/#{ben.id}" },
        ],
        'vip'               => true,
        'note'              => 'Contract until 2027.',
        'url'               => "#{base}organization/profile/#{organization.id}",
      },
    )
  end

  it 'fits its output schema in both layers' do
    %w[detailed concise].each do |response_format|
      errors = output_schema_errors(described_class.tool_output_schema, call({ organization_id: organization.id, response_format: })[:structuredContent])

      expect(errors).to be_empty, "#{response_format}: #{errors.first(3).join(' | ')}"
    end
  end

  it 'gives the model the same facts as text, the note marked and the way to the members' do
    expect(perform({ organization_id: organization.id }).text).to eq(<<~TEXT.chomp)
      Organization Example Corp (ID #{organization.id}) · domain example.com · new users of the domain join it · VIP · 2 members

      #{AI::PromptText.marked_text('Contract until 2027.', source: 'organization', field: 'note')}

      Members:
      - Anna Example (anna@example.com, VIP), user ID #{anna.id}
      - Ben Example (ben@example.com, inactive), user ID #{ben.id}

      get_user reads a member in detail by email or ID: phone, mobile, note.
    TEXT
  end

  it 'counts the members in the concise layer without listing them' do
    result = perform({ organization_id: organization.id, response_format: 'concise' })

    expect(result.content[:organization]).to include(member_count: 2, note: 'Contract until 2027.')
    expect(result.content[:organization]).not_to have_key(:members)
    expect(result.text).to end_with('The detailed layer lists the first members.')
  end

  it 'lists the first ten members and says how many there are' do
    create_list(:customer, 10, organization:)
    result = perform({ organization_id: organization.id })

    expect(result.content[:organization][:members].size).to eq(10)
    expect(result.content[:organization][:member_count]).to eq(12)
    expect(result.text).to include('12 members', 'Members: the first 10 of 12.')
  end

  it 'names an organization without members, domain and record' do
    empty = create(:organization, name: 'Quiet Ltd', active: false, sharing_mode: 'none')

    expect(perform({ organization_id: empty.id }).text).to eq("Organization Quiet Ltd (ID #{empty.id}) · inactive · 0 members")
  end

  context 'with an admin of organizations' do
    let(:agent) { create(:agent, groups: [group], roles: [Role.find_by(name: 'Agent'), create(:role, permission_names: 'admin.organization')]) }
    let(:token) { create(:token, user: agent, preferences: { permission: %w[ticket.agent admin.organization] }) }

    {
      'none'       => nil,
      'per_role'   => "members with a selected role see the others' tickets",
      'per_member' => "the selected members see the others' tickets",
      'everyone'   => "every member sees the others' tickets",
    }.each do |mode, sharing_text|
      context "with the mode #{mode}" do
        before { organization.update!(sharing_mode: mode) }

        it 'returns the mode, and says what it means in the text' do
          result = perform({ organization_id: organization.id })

          expect(result.content[:organization]).to include(sharing_mode: mode)
          expect(result.text.lines.first.chomp).to eq(
            ["Organization Example Corp (ID #{organization.id})", 'domain example.com', 'new users of the domain join it', sharing_text, 'VIP', '2 members'].compact.join(' · ')
          )
        end
      end
    end

    it 'returns the mode in both layers, fitting its output schema' do
      %w[detailed concise].each do |response_format|
        content = call({ organization_id: organization.id, response_format: })[:structuredContent]

        expect(content.dig('organization', 'sharing_mode')).to eq('everyone'), response_format
        expect(output_schema_errors(described_class.tool_output_schema, content)).to be_empty, response_format
      end
    end

    context 'when the token does not allow it' do
      let(:token) { create(:token, user: agent, preferences: { permission: %w[ticket.agent] }) }

      it 'returns no sharing information' do
        result = perform({ organization_id: organization.id })

        expect(result.content[:organization]).not_to have_key(:sharing_mode)
        expect(result.text).not_to include('the others\' tickets')
      end
    end
  end

  it 'returns no sharing information to an agent who is no admin of organizations, in either layer, whatever the token lists' do
    token = create(:token, user: agent, preferences: { permission: %w[ticket.agent admin.organization] })

    %w[detailed concise].each do |response_format|
      result = perform({ organization_id: organization.id, response_format: }, token:)

      expect(result.content[:organization]).not_to have_key(:sharing_mode), response_format
      expect(result.text).not_to include('the others\' tickets'), response_format
    end
  end

  it 'answers an organization that does not exist as not found, and needs its ID' do
    expect(perform({ organization_id: 0 }).content).to eq(error: 'not_found', message: Service::AI::Tool::NOT_FOUND_MESSAGE)
    expect(perform({}).content).to eq(error: 'invalid_arguments', message: Service::AI::Tool::Locator::Organization::NO_NAME)
  end

  context 'when the policies show the organization and its members with a field scope only' do
    let(:reader) { agent }

    before do
      { OrganizationPolicy => %i[id name active], UserPolicy => %i[id firstname lastname image image_source active] }.each do |policy_class, allowed|
        scope = ApplicationPolicy::FieldScope.new(allow: allowed)

        allow(policy_class).to receive(:new).and_wrap_original do |original, *args|
          original.call(*args).tap { |policy| allow(policy).to receive(:show?).and_return(scope) }
        end
      end
    end

    it 'leaves out the record and every detail the scope denies, of the members too' do
      content = perform({ organization_id: organization.id }).content[:organization]

      expect(content.keys).to contain_exactly(:type, :id, :name, :member_count, :members)
      expect(content[:members]).to eq([{ type: 'User', id: anna.id, name: 'Anna Example' }, { type: 'User', id: ben.id, name: 'Ben Example', active: false }])
    end

    it_behaves_like 'an AI tool returning only the fields the reader may see' do
      let(:tool_result) { perform({ organization_id: organization.id }) }
    end
  end
end
