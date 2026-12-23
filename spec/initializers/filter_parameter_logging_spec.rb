# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Parameter filter for the log' do # rubocop:disable RSpec/DescribeClass
  let(:filter) { ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters) }
  let(:marker) { 'SECRET-MARKER-4711' }

  it 'hides the value of a setting sent to the settingUpdate mutation' do
    filtered = filter.filter('operationName' => 'settingUpdate', 'variables' => { 'name' => 'proxy_password', 'value' => marker })

    expect(filtered.to_s).to not_include(marker).and include('proxy_password')
  end

  it 'hides the value in a batched request' do
    filtered = filter.filter('_json' => [{ 'operationName' => 'settingUpdate', 'variables' => { 'name' => 'proxy_password', 'value' => marker } }])

    expect(filtered.to_s).not_to include(marker)
  end
end
