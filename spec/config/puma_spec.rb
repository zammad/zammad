# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'
require 'puma/configuration'

RSpec.describe 'Puma configuration' do # rubocop:disable RSpec/DescribeClass
  subject(:configuration) do
    Puma::Configuration.new(config_files: [Rails.root.join('config/puma.rb').to_s]).tap(&:clamp)
  end

  let(:zammad_web_concurrency) { nil }
  let(:web_concurrency)        { nil }

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('ZAMMAD_WEB_CONCURRENCY').and_return(zammad_web_concurrency)
    allow(ENV).to receive(:[]).with('WEB_CONCURRENCY').and_return(web_concurrency)
    allow(Concurrent).to receive(:available_processor_count).and_return(3.5)
  end

  def workers
    configuration.options[:workers]
  end

  def worker_boot_hooks
    configuration.options.all_of(:before_worker_boot)
  end

  it 'starts no workers by default', :aggregate_failures do
    expect(workers).to eq(0)
    expect(worker_boot_hooks).to be_empty
  end

  context 'with an empty ZAMMAD_WEB_CONCURRENCY' do
    let(:zammad_web_concurrency) { ' ' }
    let(:web_concurrency)        { '2' }

    it 'falls back to WEB_CONCURRENCY', :aggregate_failures do
      expect(workers).to eq(2)
      expect(worker_boot_hooks).to be_present
    end
  end

  context 'with both variables' do
    let(:zammad_web_concurrency) { '4' }
    let(:web_concurrency)        { '2' }

    it 'prefers ZAMMAD_WEB_CONCURRENCY' do
      expect(workers).to eq(4)
    end
  end

  %w[ZAMMAD_WEB_CONCURRENCY WEB_CONCURRENCY].each do |name|
    context "with #{name}=auto" do
      let(:zammad_web_concurrency) { name == 'ZAMMAD_WEB_CONCURRENCY' ? 'auto' : nil }
      let(:web_concurrency)        { name == 'WEB_CONCURRENCY' ? 'auto' : nil }

      it 'starts a worker per available processor, rounded down', :aggregate_failures do
        expect(workers).to eq(3)
        expect(worker_boot_hooks).to be_present
      end

      context 'with less than one available processor' do
        before { allow(Concurrent).to receive(:available_processor_count).and_return(0.5) }

        it 'runs in single mode without the cluster-only hook', :aggregate_failures do
          expect(workers).to eq(0)
          expect(worker_boot_hooks).to be_empty
        end
      end
    end
  end

  %w[many AUTO].each do |value|
    context "with ZAMMAD_WEB_CONCURRENCY=#{value}" do
      let(:zammad_web_concurrency) { value }

      it 'refuses to start and names the variable and its value' do
        expect { configuration }.to raise_error(ArgumentError, %(ZAMMAD_WEB_CONCURRENCY must be an integer or 'auto' (lowercase), got "#{value}"))
      end
    end
  end
end
