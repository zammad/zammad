# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Organization ticket sharing', :aggregate_failures, type: :request do
  let(:customer_role)      { create(:role, :customer, name: 'Sharing role') }
  let!(:organization)      { create(:organization, name: 'Sharing Org', sharing_mode: 'per_role', sharing_roles: [customer_role]) }
  let(:member)             { create(:customer, organization:) }
  let(:organization_admin) { create(:agent, roles: [Role.find_by(name: 'Agent'), create(:role, permission_names: 'admin.organization')]) }
  let(:agent)              { create(:agent) }
  let(:sharing_attributes) { %w[shared sharing_mode sharing_role_ids sharing_member_ids] }

  describe 'reading' do
    context 'with an admin of organizations', authenticated_as: :organization_admin do
      it 'returns the mode, the derived flag and the selections' do
        get "/api/v1/organizations/#{organization.id}", as: :json

        expect(json_response).to include('shared' => true, 'sharing_mode' => 'per_role', 'sharing_role_ids' => [customer_role.id], 'sharing_member_ids' => [])
      end

      it 'returns them on index, expand and full' do
        get '/api/v1/organizations', as: :json
        expect(json_response.find { |elem| elem['id'] == organization.id }.keys).to include(*sharing_attributes)

        get "/api/v1/organizations/#{organization.id}?expand=true", as: :json
        expect(json_response).to include('sharing_mode' => 'per_role', 'sharing_roles' => ['Sharing role'])

        get "/api/v1/organizations/#{organization.id}?full=true", as: :json
        expect(json_response.dig('assets', 'Organization', organization.id.to_s).keys).to include(*sharing_attributes)
      end
    end

    context 'with an agent', authenticated_as: :agent do
      it 'returns none of them on show, index, expand and full' do
        get "/api/v1/organizations/#{organization.id}", as: :json
        expect(json_response.keys).to include('name').and(not_include(*sharing_attributes))

        get '/api/v1/organizations', as: :json
        expect(json_response.find { |elem| elem['id'] == organization.id }.keys).not_to include(*sharing_attributes)

        get "/api/v1/organizations/#{organization.id}?expand=true", as: :json
        expect(json_response.keys).not_to include('sharing_roles', *sharing_attributes)

        get "/api/v1/organizations/#{organization.id}?full=true", as: :json
        expect(json_response.dig('assets', 'Organization', organization.id.to_s).keys).not_to include(*sharing_attributes)
      end
    end

    context 'with a member customer', authenticated_as: :member do
      it 'returns none of them' do
        get "/api/v1/organizations/#{organization.id}", as: :json

        expect(json_response.keys).to contain_exactly('id', 'name', 'active')
      end
    end
  end

  describe 'reading a list' do
    def selection_queries(path, statement: %r{organizations_sharing_members})
      queries  = 0
      callback = ->(*, payload) { queries += 1 if payload[:sql].match?(statement) && !payload[:cached] }

      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { get path, as: :json }

      expect(response).to have_http_status(:ok)
      queries
    end

    before do
      create_list(:organization, 6, :sharing_per_member).each do |organization|
        organization.update!(sharing_members: [create(:customer, organization:)])
      end
    end

    context 'with an admin of organizations', authenticated_as: :organization_admin do
      it 'reads the selections of a page at once', :aggregate_failures do
        formats = %w[plain expand=true full=true]

        %w[/api/v1/organizations /api/v1/organizations/search?query=*].each do |path|
          formats.each do |format|
            expect(selection_queries("#{path}#{path.include?('?') ? '&' : '?'}per_page=3&#{format}"))
              .to eq(selection_queries("#{path}#{path.include?('?') ? '&' : '?'}per_page=8&#{format}")).and eq(1)
          end
        end
      end

      it 'returns the selections read at once' do
        get '/api/v1/organizations?per_page=50', as: :json

        expect(json_response.select { |row| row['sharing_mode'] == 'per_member' }.pluck('sharing_member_ids')).to all(be_one)
      end
    end

    context 'with an agent', authenticated_as: :agent do
      it 'reads no selection' do
        expect(selection_queries('/api/v1/organizations?per_page=8')).to eq(0)
      end

      it 'reads the role names of an expanded page at once' do
        role_names = %r{\ASELECT "(roles|organizations_sharing_roles)"\.\*}

        expect(selection_queries('/api/v1/organizations?per_page=3&expand=true', statement: role_names))
          .to eq(selection_queries('/api/v1/organizations?per_page=8&expand=true', statement: role_names))
      end
    end
  end

  describe 'history' do
    let(:history_attributes) { json_response['history'].pluck('attribute') }

    before do
      organization.update!(sharing_mode: 'per_member', sharing_members: [member], note: 'Changed')
    end

    context 'with an admin of organizations', authenticated_as: :organization_admin do
      it 'lists the changes of the ticket sharing' do
        get "/api/v1/organizations/history/#{organization.id}", as: :json

        expect(history_attributes).to include('sharing_mode', 'sharing_roles', 'sharing_members', 'note')
      end
    end

    context 'with an agent', authenticated_as: :agent do
      it 'leaves out the changes of the ticket sharing' do
        get "/api/v1/organizations/history/#{organization.id}", as: :json

        expect(history_attributes).to include('note').and(not_include('sharing_mode', 'sharing_roles', 'sharing_members'))
      end
    end
  end

  describe 'creating' do
    context 'with an admin of organizations', authenticated_as: :organization_admin do
      it 'writes the mode and the selection' do
        post '/api/v1/organizations', params: { name: 'New Org', sharing_mode: 'per_role', sharing_role_ids: [customer_role.id] }, as: :json

        expect(response).to have_http_status(:created)
        expect(Organization.find_by(name: 'New Org')).to have_attributes(sharing_mode: 'per_role', sharing_roles: [customer_role])
      end

      it 'maps the flag to the mode everyone' do
        post '/api/v1/organizations', params: { name: 'New Org', shared: true }, as: :json

        expect(response).to have_http_status(:created)
        expect(json_response).to include('shared' => true, 'sharing_mode' => 'everyone')
      end
    end

    context 'with an agent', authenticated_as: :agent do
      it 'creates an organization without ticket sharing' do
        post '/api/v1/organizations', params: { name: 'New Org' }, as: :json

        expect(response).to have_http_status(:created)
        expect(Organization.find_by(name: 'New Org')).to have_attributes(sharing_mode: 'none')
      end

      it 'takes the flag that equals the default' do
        post '/api/v1/organizations', params: { name: 'New Org', shared: false, sharing_role_ids: [] }, as: :json

        expect(response).to have_http_status(:created)
      end

      it 'rejects ticket sharing and creates nothing' do
        post '/api/v1/organizations', params: { name: 'New Org', shared: true }, as: :json

        expect(response).to have_http_status(:forbidden)
        expect(json_response['error']).to eq('Ticket sharing can only be changed by users with the admin.organization permission.')
        expect(Organization.find_by(name: 'New Org')).to be_nil
      end
    end
  end

  describe 'updating' do
    context 'with an admin of organizations', authenticated_as: :organization_admin do
      it 'leaves the ticket sharing alone when the request sends none of it' do
        allow(Service::Organization::SharingChanges).to receive(:new).and_call_original

        put "/api/v1/organizations/#{organization.id}", params: { note: 'Changed' }, as: :json

        expect(response).to have_http_status(:ok)
        expect(Service::Organization::SharingChanges).not_to have_received(:new)
      end

      it 'maps the flag false to the mode none and drops the selection' do
        put "/api/v1/organizations/#{organization.id}", params: { shared: false }, as: :json

        expect(response).to have_http_status(:ok)
        expect(organization.reload).to have_attributes(sharing_mode: 'none', sharing_roles: [])
      end

      it 'maps the flag true to the mode everyone and drops the selection' do
        put "/api/v1/organizations/#{organization.id}", params: { shared: true }, as: :json

        expect(response).to have_http_status(:ok)
        expect(organization.reload).to have_attributes(sharing_mode: 'everyone', sharing_roles: [])
      end

      it 'lets the mode decide over the flag' do
        put "/api/v1/organizations/#{organization.id}", params: { shared: true, sharing_mode: 'per_role' }, as: :json

        expect(response).to have_http_status(:ok)
        expect(organization.reload).to have_attributes(sharing_mode: 'per_role', sharing_roles: [customer_role])
      end

      it 'writes the member selection' do
        put "/api/v1/organizations/#{organization.id}", params: { sharing_mode: 'per_member', sharing_member_ids: [member.id] }, as: :json

        expect(response).to have_http_status(:ok)
        expect(organization.reload).to have_attributes(sharing_mode: 'per_member', sharing_members: [member], sharing_roles: [])
        expect(json_response).to include('sharing_member_ids' => [member.id])
      end

      it 'rejects a selection that is no list of ids' do
        put "/api/v1/organizations/#{organization.id}", params: { sharing_role_ids: { id: customer_role.id } }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
      end

      it 'rejects an unknown member' do
        put "/api/v1/organizations/#{organization.id}", params: { sharing_mode: 'per_member', sharing_member_ids: [User.maximum(:id).to_i + 1] }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(organization.reload).to have_attributes(sharing_mode: 'per_role')
      end
    end

    context 'with an agent', authenticated_as: :agent do
      it 'takes back the unchanged values a client read before' do
        put "/api/v1/organizations/#{organization.id}", params: { name: 'Renamed', shared: true, sharing_mode: 'per_role', sharing_role_ids: [customer_role.id] }, as: :json

        expect(response).to have_http_status(:ok)
        expect(organization.reload).to have_attributes(name: 'Renamed', sharing_mode: 'per_role', sharing_roles: [customer_role])
      end

      it 'ignores the flag alone that equals the derived one' do
        put "/api/v1/organizations/#{organization.id}", params: { name: 'Renamed', shared: true }, as: :json

        expect(response).to have_http_status(:ok)
        expect(organization.reload).to have_attributes(name: 'Renamed', sharing_mode: 'per_role', sharing_roles: [customer_role])
      end

      it 'ignores selections by name' do
        put "/api/v1/organizations/#{organization.id}", params: { name: 'Renamed', sharing_roles: [], sharing_members: [member.login] }, as: :json

        expect(response).to have_http_status(:ok)
        expect(organization.reload).to have_attributes(name: 'Renamed', sharing_roles: [customer_role], sharing_members: [])
      end

      {
        'the flag'      => { shared: false },
        'the mode'      => { sharing_mode: 'everyone' },
        'the selection' => { sharing_role_ids: [] },
      }.each do |description, data|
        it "rejects a change of #{description} and writes nothing" do
          put "/api/v1/organizations/#{organization.id}", params: data.merge(name: 'Renamed'), as: :json

          expect(response).to have_http_status(:forbidden)
          expect(organization.reload).to have_attributes(name: 'Sharing Org', sharing_mode: 'per_role', sharing_roles: [customer_role])
        end
      end
    end
  end

  describe 'CSV import' do
    let(:csv) { "id;name;shared\n;Imported Org;true\n#{organization.id};#{organization.name};false\n" }

    before do
      post '/api/v1/organizations/import', params: { data: csv, col_sep: ';' }, as: :json
    end

    context 'with an admin', authenticated_as: :admin do
      let(:admin) { create(:admin) }

      it 'maps the flag' do
        expect(json_response).to include('result' => 'success')
        expect(Organization.find_by(name: 'Imported Org')).to have_attributes(sharing_mode: 'everyone')
        expect(organization.reload).to have_attributes(sharing_mode: 'none', sharing_roles: [])
      end

      context 'with the member selection' do
        let(:csv) { "id;name;sharing_mode;sharing_member_ids\n#{organization.id};#{organization.name};per_member;#{member.id}\n" }

        it 'writes it' do
          expect(json_response).to include('result' => 'success')
          expect(organization.reload).to have_attributes(sharing_mode: 'per_member', sharing_members: [member])
        end
      end
    end

    context 'with an admin of users only', authenticated_as: :user_admin do
      let(:user_admin) { create(:agent, roles: [Role.find_by(name: 'Agent'), create(:role, permission_names: 'admin.user')]) }

      it 'rejects the changed rows and imports nothing' do
        expect(json_response).to include('result' => 'failed')
        expect(json_response['errors']).to eq([
                                                'Line 1: Ticket sharing can only be changed by users with the admin.organization permission.',
                                                'Line 2: Ticket sharing can only be changed by users with the admin.organization permission.',
                                              ])
        expect(Organization.find_by(name: 'Imported Org')).to be_nil
        expect(organization.reload).to have_attributes(sharing_mode: 'per_role')
      end

      context 'with unchanged values' do
        let(:csv) { "id;name;shared\n;Imported Org;false\n#{organization.id};Renamed;true\n" }

        it 'imports the rows without the ticket sharing in the response' do
          expect(json_response).to include('result' => 'success')
          expect(json_response['records'].flat_map(&:keys)).to include('name').and(not_include(*sharing_attributes))
          expect(Organization.find_by(name: 'Imported Org')).to have_attributes(sharing_mode: 'none')
          expect(organization.reload).to have_attributes(name: 'Renamed', sharing_mode: 'per_role', sharing_roles: [customer_role])
        end
      end

      context 'with a changed selection' do
        let(:csv) { "id;name;sharing_role_ids\n#{organization.id};#{organization.name};#{create(:role, :customer).id}\n" }

        it 'rejects the row' do
          expect(json_response['errors']).to eq(['Line 1: Ticket sharing can only be changed by users with the admin.organization permission.'])
        end
      end

      context 'with a member selection by login' do
        let(:csv) { "id;name;sharing_members\n#{organization.id};Renamed;#{member.login}\n" }

        it 'ignores it' do
          expect(json_response).to include('result' => 'success')
          expect(organization.reload).to have_attributes(name: 'Renamed', sharing_members: [])
        end
      end
    end
  end
end
