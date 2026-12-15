# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

# The shared setup (spec/support/playwright/shared_setup.rb) when its transaction ends outside of
#   Rails. A temporary table stands in for the auto wizard, so the COMMIT keeps nothing else.
RSpec.describe 'Playwright support > Shared setup transaction' do
  self.use_transactional_tests = false

  let(:connection) { ActiveRecord::Base.lease_connection }

  before do
    allow(PlaywrightNative::SharedSetup).to receive(:set_up) do
      connection.execute('CREATE TEMPORARY TABLE shared_setup_probe (value text)')
      connection.execute("INSERT INTO shared_setup_probe VALUES ('set up')")
    end

    PlaywrightNative::SharedSetup.open
    connection.execute('COMMIT')
  end

  after do
    ActiveRecord::Base.lease_connection.execute('DROP TABLE IF EXISTS shared_setup_probe')
  end

  def expect_released
    expect(PlaywrightNative::SharedSetup.open?).to be false
    expect(ActiveRecord::Base.lease_connection).to have_attributes(pinned: false, transaction_open?: false)
  end

  it 'fails on closing, and releases the connection' do
    expect { PlaywrightNative::SharedSetup.close }.to raise_error(%r{ended outside of Rails})
    expect_released
  end

  it 'reports the failure before after(:context) hooks instead of raising, and releases the connection' do
    allow(RSpec.configuration.reporter).to receive(:notify_non_example_exception)

    Object.new.extend(PlaywrightNative::SharedSetup::ContextHooks).__send__(:close_shared_setup, :after)

    expect(RSpec.configuration.reporter).to have_received(:notify_non_example_exception).with(having_attributes(message: %r{ended outside of Rails}), anything)
    expect_released
  end

  it 'fails on the next opening, and releases the connection' do
    expect { PlaywrightNative::SharedSetup.open }.to raise_error(%r{ended outside of Rails})
    expect_released
  end
end
