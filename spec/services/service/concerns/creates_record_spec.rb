# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::Concerns::CreatesRecord do
  subject(:service) { service_class.new(data: { name: 'Greeting', content: 'Hello' }) }

  let(:service_class) do
    Class.new(Service::Base) do
      include Service::Concerns::CreatesRecord

      creates TextModule

      private

      def prepare(data)
        data.merge(keywords: 'prepared')
      end
    end
  end

  let(:user) { create(:admin) }

  before { UserInfo.current_user_id = user.id }

  it 'creates a record of the named model from the prepared data' do
    expect(service.execute).to be_a(TextModule).and have_attributes(name: 'Greeting', keywords: 'prepared', persisted?: true)
  end

  context 'when the policy does not allow the user to create it' do
    let(:user) { create(:agent) }

    it 'creates nothing' do
      expect { service.execute }.to raise_error(Pundit::NotAuthorizedError).and not_change(TextModule, :count)
    end
  end

  it 'requires a current user' do
    expect(service_class.current_user_required).to be(true)
  end
end
