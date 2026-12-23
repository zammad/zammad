# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Gql::FrontendAttributes::SettingForm do
  subject(:frontend_attributes) { described_class.new(setting) }

  context 'with a single field' do
    let(:setting) { Setting.find_by(name: 'product_name') }

    it 'describes the field like an object manager attribute' do
      expect(frontend_attributes.attributes).to contain_exactly(
        include(name: 'product_name', display: 'Product Name', data_type: 'input', data_option: include(null: false), is_internal: true)
      )
    end
  end

  context 'with several fields' do
    let(:setting) { Setting.find_by(name: 'session_timeout') }

    it 'describes every field' do
      expect(frontend_attributes.attributes.pluck(:name)).to include('default', 'admin')
    end
  end

  context 'with options named differently in the legacy form definition' do
    let(:setting) { Setting.find_by(name: 'auth_github_credentials') }

    it 'renames them to the object manager options' do
      secret = described_class.new(setting).send(:form_fields).find { |field| field[:input_type] }

      expect(described_class.new(setting).send(:attribute, secret)[:data_option]).to include(type: secret[:input_type]).and(not_include(:input_type))
    end
  end

  context 'with a custom editor of the legacy page' do
    it 'describes the editors the new frontend knows' do
      expect(described_class.new(Setting.find_by(name: 'locale_default')).attributes).to contain_exactly(include(data_type: 'select'))
    end

    it 'leaves out the ones it does not know yet' do
      expect(described_class.new(Setting.find_by(name: 'product_logo')).attributes).to be_nil
    end
  end

  it 'only delivers field types of the object manager vocabulary, for every setting' do
    data_types = Setting.all.filter_map { |setting| described_class.new(setting).attributes }.flatten.pluck(:data_type)

    expect(data_types - ObjectManager::Attribute::DATA_TYPES).to be_empty
  end
end
