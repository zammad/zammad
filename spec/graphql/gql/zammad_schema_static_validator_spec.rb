# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::ZammadSchema do
  describe '.static_validator' do
    let(:zammad_rules)    { [GraphqlValidations::DirectivesCount, GraphqlValidations::AliasesCount, GraphqlValidations::FieldUnique] }
    let(:visitor_classes) { [] }

    before do
      allow(GraphQL::StaticValidation::ValidationContext).to receive(:new).and_wrap_original do |original, query, visitor_class, *args|
        visitor_classes << visitor_class
        original.call(query, visitor_class, *args)
      end

      described_class.execute('{ __typename }')
      described_class.execute('query other { __typename }')
    end

    it 'validates all queries with the same visitor class' do
      expect(visitor_classes).to eq([visitor_classes.first] * 2)
    end

    it 'applies the Zammad rules and the ones of the gem' do
      expect(visitor_classes.first.ancestors).to include(*zammad_rules, *GraphQL::StaticValidation::ALL_RULES)
    end

    it 'uses another visitor class for other rules' do
      expect(GraphQL::StaticValidation::BaseVisitor.including_rules(zammad_rules)).not_to eq(visitor_classes.first)
    end
  end
end
