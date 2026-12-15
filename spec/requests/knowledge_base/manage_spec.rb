# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'KnowledgeBase manage', authenticated_as: :user, type: :request do
  include_context 'basic Knowledge Base'

  let(:user) { create(:user, roles: [create(:role, permission_names: 'admin.knowledge_base')]) }

  describe 'granular permissions of a knowledge base' do
    let(:role)                { create(:role, permission_names: 'knowledge_base.reader') }
    let(:permission)          { create(:knowledge_base_permission, permissionable: knowledge_base, role:, access: 'none') }
    let(:category_permission) { create(:knowledge_base_permission, permissionable: category, role:, access: 'none') }

    let(:new_knowledge_base_params) do
      attributes_for(:knowledge_base).merge(kb_locales_attributes: [{ system_locale_id: Locale.first.id, primary: true }])
    end

    before { permission }

    it 'updates the knowledge base but keeps its permissions when given an empty list of ids', :aggregate_failures do
      put "/api/v1/knowledge_bases/manage/#{knowledge_base.id}", params: { color_header: '#123456', permission_ids: [] }, as: :json

      expect(response).to have_http_status(:ok)
      expect(knowledge_base.reload).to have_attributes(color_header: '#123456', permission_ids: [permission.id])
    end

    it 'keeps the permissions of the knowledge base and of the category when given other ids', :aggregate_failures do
      put "/api/v1/knowledge_bases/manage/#{knowledge_base.id}", params: { permission_ids: [category_permission.id] }, as: :json

      expect(response).to have_http_status(:ok)
      expect(knowledge_base.reload.permission_ids).to eq([permission.id])
      expect(category_permission.reload.permissionable).to eq(category)
    end

    it 'updates the knowledge base when given an id that does not exist', :aggregate_failures do
      put "/api/v1/knowledge_bases/manage/#{knowledge_base.id}", params: { color_header: '#123456', permission_ids: [0] }, as: :json

      expect(response).to have_http_status(:ok)
      expect(knowledge_base.reload).to have_attributes(color_header: '#123456', permission_ids: [permission.id])
    end

    it 'keeps the permissions of the knowledge base when given an empty list of names', :aggregate_failures do
      put "/api/v1/knowledge_bases/manage/#{knowledge_base.id}", params: { permissions: [] }, as: :json

      expect(response).to have_http_status(:ok)
      expect(knowledge_base.reload.permission_ids).to eq([permission.id])
    end

    it 'creates a knowledge base without permissions', :aggregate_failures do
      post '/api/v1/knowledge_bases/manage', params: { **new_knowledge_base_params, permission_ids: [permission.id] }, as: :json

      expect(response).to have_http_status(:created)
      expect(KnowledgeBase.find(json_response['id']).permission_ids).to be_empty
      expect(permission.reload.permissionable).to eq(knowledge_base)
    end

    it 'lists the effective permissions of the knowledge base, but not the ids of its permissions', :aggregate_failures do
      put "/api/v1/knowledge_bases/manage/#{knowledge_base.id}", params: { color_header: '#123456' }, as: :json

      expect(response).to have_http_status(:ok)
      expect(json_response).not_to include('permission_ids')
      expect(json_response['permissions_effective']).to contain_exactly(include('role_id' => role.id, 'access' => 'none'))
    end
  end
end
