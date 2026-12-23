# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require_relative '../../../../.dev/rubocop/cop/zammad/qualify_shadowed_model'

RSpec.describe RuboCop::Cop::Zammad::QualifyShadowedModel, type: :rubocop do
  it 'rejects a model that an outer namespace has a constant of the same name for' do
    expect_offense(<<~RUBY)
      module Gql::Mutations
        class User::Current::Update < BaseMutation
          def resolve(id:)
            Group.find(id)
            ^^^^^ `Group` resolves to `Gql::Mutations::Group` here, not to the model. Use `::Group`.
          end
        end
      end
    RUBY

    expect_correction(<<~RUBY)
      module Gql::Mutations
        class User::Current::Update < BaseMutation
          def resolve(id:)
            ::Group.find(id)
          end
        end
      end
    RUBY
  end

  it 'accepts a model name that an enclosing class defines as its own constant' do
    expect_no_offenses(<<~RUBY)
      module Gql::Mutations
        class User::Current::Update < BaseMutation
          Group = Struct.new(:id)

          def build(id)
            Group.new(id)
          end
        end
      end
    RUBY
  end

  it 'accepts a model name that an enclosing class defines as a nested class' do
    expect_no_offenses(<<~RUBY)
      module Gql::Mutations
        class User::Current::Update < BaseMutation
          class Group; end

          def build
            Group.new
          end
        end
      end
    RUBY
  end

  it 'rejects a model that the shadowing namespace itself defines in the same file' do
    expect_offense(<<~RUBY)
      module Gql::Mutations
        module Group; end

        class User::Current::Update < BaseMutation
          def resolve(id:)
            Group.find(id)
            ^^^^^ `Group` resolves to `Gql::Mutations::Group` here, not to the model. Use `::Group`.
          end
        end
      end
    RUBY
  end

  it 'rejects a model used in a class body before the class defines its own constant' do
    expect_offense(<<~RUBY)
      module Gql::Mutations
        class User::Current::Update < BaseMutation
          MODEL = Group
                  ^^^^^ `Group` resolves to `Gql::Mutations::Group` here, not to the model. Use `::Group`.
          Group = Struct.new(:id)
        end
      end
    RUBY
  end

  it 'accepts a model name inside the body of the nested class of that name' do
    expect_no_offenses(<<~RUBY)
      module Gql::Mutations
        class User::Current::Update < BaseMutation
          class Group
            MODEL = Group
          end
        end
      end
    RUBY
  end

  it 'accepts a model name inside the body of the nested module of that name' do
    expect_no_offenses(<<~RUBY)
      module Gql::Mutations
        class User::Current::Update < BaseMutation
          module Group
            MODEL = Group
          end
        end
      end
    RUBY
  end

  it 'accepts a qualified model' do
    expect_no_offenses(<<~RUBY)
      module Gql::Mutations
        class User::Current::Update < BaseMutation
          def resolve(id:)
            ::Group.find(id)
          end
        end
      end
    RUBY
  end

  it 'accepts a model in a compact class definition, which does not open the namespace' do
    expect_no_offenses(<<~RUBY)
      class Gql::Mutations::User::Current::Update < Gql::Mutations::BaseMutation
        def resolve(id:)
          Group.find(id)
        end
      end
    RUBY
  end

  it 'accepts the namespace itself' do
    expect_no_offenses(<<~RUBY)
      module Gql::Mutations
        class Group::Add < BaseMutation
          def resolve
            Group::Update
          end
        end
      end
    RUBY
  end

  it 'accepts a model the namespace has no constant for' do
    expect_no_offenses(<<~RUBY)
      module Gql::Mutations
        class User::Current::Update < BaseMutation
          def resolve(id:)
            Calendar.find(id)
          end
        end
      end
    RUBY
  end

  it 'accepts a nested constant of the innermost class' do
    expect_no_offenses(<<~RUBY)
      module Service::AI::Tool::CreateArticle
        class Preparation
          def channel_class
            Channel.for_type('email')
          end
        end
      end
    RUBY
  end

  it 'invalidates the cached results when a model or namespace is added' do
    checksum = described_class.build_inventory_checksum

    allow(Dir).to receive(:glob).and_call_original
    allow(Dir).to receive(:glob).with('app/services/service/**/*', base: described_class::ROOT).and_return(['app/services/service/calendar'])

    expect(described_class.build_inventory_checksum).not_to eq(checksum)
  end
end
