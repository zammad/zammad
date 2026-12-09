# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Service::System::ActivateEmailNotificationChannel do
  let(:channel) { create(:email_notification_channel, :google, active: false, status_out: 'error', last_log_out: 'failed') }
  let(:others)  { Channel.in_area('Email::Notification').where.not(id: channel.id).reorder(:id) }

  before { others.first.update!(active: true) }

  it 'leaves the given channel as the only active one', :aggregate_failures do
    described_class.execute(channel:)

    expect(channel.reload).to have_attributes(active: true, status_out: 'ok', last_log_out: nil)
    expect(others.pluck(:active)).to all(be(false))
  end

  it 'keeps the setup of the other channels' do
    expect { described_class.execute(channel:) }.not_to change { others.reload.map(&:options) }
  end
end
