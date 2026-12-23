# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::Mutations::Group::Update, :aggregate_failures, type: :graphql do
  let(:query) do
    <<~QUERY
      mutation groupUpdate($id: ID!, $input: GroupInput!) {
        groupUpdate(id: $id, input: $input) {
          group {
            parentId
            emailAddressId
            signatureId
          }
          errors {
            message
            field
          }
        }
      }
    QUERY
  end
  let(:group)         { create(:group, parent: create(:group), email_address: create(:email_address), signature: create(:signature)) }
  let(:parent)        { create(:group) }
  let(:email_address) { create(:email_address) }
  let(:signature)     { create(:signature) }

  before do
    gql.execute(query, variables: { id: gql.id(group), input: })
  end

  context 'with an admin', authenticated_as: :admin do
    let(:admin) { create(:admin) }

    context 'with relations of the expected models' do
      let(:input) { { parentId: gql.id(parent), emailAddressId: gql.id(email_address), signatureId: gql.id(signature) } }

      it 'saves the relations' do
        expect(group.reload).to have_attributes(parent_id: parent.id, email_address_id: email_address.id, signature_id: signature.id)
      end
    end

    context 'with cleared relations' do
      let(:input) { { parentId: nil, emailAddressId: nil, signatureId: nil } }

      it 'removes the relations' do
        expect(group.reload).to have_attributes(parent_id: nil, email_address_id: nil, signature_id: nil)
      end
    end

    # A record of another model with the same internal ID must not end up as the relation.
    shared_examples 'rejecting an ID of another model' do |key, attribute|
      let(:other_model_id) { Gql::ZammadSchema.id_from_internal_id('Ticket', group.public_send(attribute)) }
      let(:input)          { { key => other_model_id } }

      it 'raises an error and leaves the relation alone' do
        expect(gql.result.error_type).to eq(ActiveRecord::RecordNotFound)
        expect { group.reload }.not_to change { group.public_send(attribute) }
      end
    end

    it_behaves_like 'rejecting an ID of another model', :parentId, :parent_id
    it_behaves_like 'rejecting an ID of another model', :emailAddressId, :email_address_id
    it_behaves_like 'rejecting an ID of another model', :signatureId, :signature_id
  end

  context 'with an agent', authenticated_as: :agent do
    let(:agent) { create(:agent, groups: [group]) }
    let(:input) { { parentId: gql.id(parent) } }

    it 'raises an authorization error and leaves the group alone' do
      expect(gql.result.error_type).to eq(Exceptions::Forbidden)
      expect { group.reload }.not_to change(group, :parent_id)
    end
  end

  it_behaves_like 'graphql responds with error if unauthenticated' do
    let(:input) { { parentId: gql.id(parent) } }
  end
end
