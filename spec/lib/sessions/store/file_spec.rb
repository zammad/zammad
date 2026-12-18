# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Sessions::Store::File do
  let(:instance) { described_class.new }

  describe '#destroy' do
    let(:client_id) { 'abc123' }

    context 'when using single-worker sessions' do
      before do
        instance.create(client_id, 'test_data')
      end

      it 'destroys the session' do
        expect { instance.destroy(client_id) }
          .to change { instance.session_exists?(client_id) }
          .to(false)
      end
    end

    context 'when using multi-worker sessions' do
      let(:node) { 'node1' }

      before do
        instance.create_node_session(node, client_id, 'test_data')
      end

      def count_node_sessions
        i = 0

        instance.each_session_by_node(node) { |_client_id| i += 1 }

        i
      end

      it 'destroys the session' do
        expect { instance.destroy(client_id) }
          .to change { count_node_sessions }
          .by(-1)
      end
    end

    context 'when client_id contains path traversal' do
      let(:traversal_id) { '../path_traversal_test' }

      it 'raises ArgumentError' do
        expect { instance.destroy(traversal_id) }
          .to raise_error(ArgumentError, %r{Invalid client_id})
      end
    end
  end

  describe '#get' do
    context 'when client_id contains path traversal' do
      it 'raises ArgumentError' do
        expect { instance.get('../etc/passwd') }
          .to raise_error(ArgumentError, %r{Invalid client_id})
      end
    end
  end

  describe '#create' do
    context 'when the session exists already' do
      let(:client_id) { '190384' }

      before do
        instance.create(client_id, { user: {}, meta: {} }.to_json)
      end

      after do
        instance.destroy(client_id)
      end

      it 'replaces the session data' do
        instance.create(client_id, { user: { 'id' => 1 }, meta: {} }.to_json)

        expect(instance.get(client_id)).to include(user: { 'id' => 1 })
      end

      it 'leaves only the session file' do
        instance.create(client_id, { user: { 'id' => 1 }, meta: {} }.to_json)

        expect(Dir.children(instance.send(:safe_session_path, client_id))).to eq(['session'])
      end

      # The login creates the session again, while broadcasts read every session.
      it 'keeps the session while it is read at the same time' do
        lost = 200.times.count do
          reader = Thread.new { 20.times { instance.get(client_id) } }
          instance.create(client_id, { user: { 'id' => 1 }, meta: {} }.to_json)
          reader.join

          next false if instance.session_exists?(client_id)

          instance.create(client_id, { user: {}, meta: {} }.to_json)
          true
        end

        expect(lost).to be_zero
      end
    end

    context 'when client_id contains path traversal' do
      it 'raises ArgumentError' do
        expect { instance.create('../malicious', '{}') }
          .to raise_error(ArgumentError, %r{Invalid client_id})
      end
    end
  end

  describe '#touch' do
    let(:client_id) { '190385' }

    before do
      instance.create(client_id, { user: { 'id' => 1 }, meta: { last_ping: 1 } }.to_json)
    end

    after do
      instance.destroy(client_id)
    end

    it 'updates the ping' do
      instance.touch(client_id, 2)

      expect(instance.get(client_id)).to include(user: { 'id' => 1 }, meta: { last_ping: 2 })
    end

    it 'leaves only the session file' do
      instance.touch(client_id, 2)

      expect(Dir.children(instance.send(:safe_session_path, client_id))).to eq(['session'])
    end

    it 'returns false without a session' do
      expect(instance.touch('190386', 2)).to be(false)
    end

    # A sign-out logs the client out by creating its session again, in another process or thread.
    it 'keeps a session created again while the ping is written' do
      content = { user: {}, meta: { last_ping: 3 } }.to_json
      creator = nil

      allow(JSON).to receive(:parse).and_wrap_original do |original, *args|
        original.call(*args).tap do
          next if creator

          creator = Thread.new { instance.create(client_id, content) }
          # Done at once, unless it has to wait for the ping to be written.
          creator.join(0.5)
        end
      end

      instance.touch(client_id, 2)
      creator.join

      expect(instance.get(client_id)).to include(user: {}, meta: { last_ping: 3 })
    end
  end

  describe '#send_data' do
    let(:client_id) { 'abc123' }
    let(:data)      { { event: 'test', payload: 'hello' } }

    context 'when session directory exists' do
      before do
        instance.create(client_id, '{}')
      end

      after do
        instance.destroy(client_id)
      end

      it 'returns true' do
        expect(instance.send_data(client_id, data)).to be(true)
      end

      it 'creates a message file' do
        instance.send_data(client_id, data)

        message_files = Dir.glob("#{instance.send(:safe_session_path, client_id)}/send-*")
        expect(message_files).not_to be_empty
      end

      it 'writes the correct JSON content' do
        instance.send_data(client_id, data)

        message_files = Dir.glob("#{instance.send(:safe_session_path, client_id)}/send-*")
        content = JSON.parse(File.read(message_files.first))
        expect(content).to include('event' => 'test')
      end
    end

    context 'when session directory does not exist' do
      it 'returns false' do
        expect(instance.send_data(client_id, data)).to be(false)
      end
    end

    context 'when client_id contains path traversal' do
      it 'raises ArgumentError' do
        expect { instance.send_data('../malicious', data) }
          .to raise_error(ArgumentError, %r{Invalid client_id})
      end
    end
  end

  describe '#get_many' do
    before do
      instance.create('a1', { user: { 'id' => 1 }, meta: { type: 'websocket' } }.to_json)
      instance.create('a2', { user: {}, meta: { type: 'ajax' } }.to_json)
      instance.create('a3', { user: { 'id' => 3 }, meta: { type: 'websocket' } }.to_json)
      File.delete("#{instance.send(:safe_session_path, 'a2')}/session")
    end

    after do
      %w[a1 a2 a3].each { instance.destroy(it) }
    end

    it 'returns the sessions by client id, like #get' do
      expect(instance.get_many(%w[a3 a1])).to eq('a3' => instance.get('a3'), 'a1' => instance.get('a1'))
    end

    it 'removes a session whose value is missing' do
      expect { instance.get_many(%w[a1 a2 a3]) }
        .to change { instance.sessions.include?('a2') }
        .to(false)
    end

    it 'leaves out a session whose value is missing' do
      expect(instance.get_many(%w[a1 a2 a3]).keys).to eq(%w[a1 a3])
    end

    it 'returns an empty hash without client ids' do
      expect(instance.get_many([])).to eq({})
    end
  end

  describe '#send_data_many' do
    before do
      %w[a1 a2].each { instance.create(it, { user: { 'id' => 1 }, meta: {} }.to_json) }
    end

    after do
      %w[a1 a2].each { instance.destroy(it) }
    end

    it 'keeps the order of the messages per client', :aggregate_failures do
      instance.send_data_many([['a1', { event: 'one' }], ['a2', { event: 'one' }], ['a1', { event: 'two' }], ['a2', { event: 'three' }]])

      expect(instance.queue('a1').pluck('event')).to eq(%w[one two])
      expect(instance.queue('a2').pluck('event')).to eq(%w[one three])
    end

    it 'does nothing without messages' do
      expect { instance.send_data_many([]) }.not_to raise_error
    end
  end

  describe '#new_message_filename_for' do
    let(:client_id) { 'abc123' }

    context 'when session directory exists' do
      before do
        instance.create(client_id, '{}')
      end

      after do
        instance.destroy(client_id)
      end

      it 'returns a path starting with send-' do
        result = instance.send(:new_message_filename_for, client_id)
        expect(result).to include('/send-')
      end
    end

    context 'when session directory does not exist' do
      it 'returns nil' do
        expect(instance.send(:new_message_filename_for, client_id)).to be_nil
      end
    end

    context 'when client_id contains path traversal' do
      it 'raises ArgumentError' do
        expect { instance.send(:new_message_filename_for, '../malicious') }
          .to raise_error(ArgumentError, %r{Invalid client_id})
      end
    end
  end

  describe '#clear_queue' do
    let(:client_id) { 'abc123' }

    before do
      instance.create(client_id, { user: { 'id' => 1 }, meta: {} }.to_json)
      instance.send_data(client_id, { event: 'test' })
    end

    after do
      instance.destroy(client_id)
    end

    it 'removes the queued messages' do
      instance.clear_queue(client_id)

      expect(instance.queue(client_id)).to be_empty
    end

    it 'keeps the session' do
      instance.clear_queue(client_id)

      expect(instance.get(client_id)).to include(user: { 'id' => 1 })
    end
  end

  describe '#queue' do
    let(:client_id) { 'abc123' }

    before do
      instance.create(client_id, '{}')
      instance.send_data(client_id, { event: 'test' })
    end

    after do
      instance.destroy(client_id)
    end

    it 'skips a message removed while the queue is read' do
      allow(File).to receive(:open).and_call_original
      allow(File).to receive(:open).with(%r{/send-}, 'rb').and_raise(Errno::ENOENT)

      expect(instance.queue(client_id)).to be_empty
    end
  end
end
