# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe AI::Provider::Anthropic do
  subject(:ai_provider) { described_class.new(config: { token: 'test-key' }) }

  let(:request_bodies) { [] }

  let(:response) do
    UserAgent::Result.new(
      success: true,
      code:    200,
      data:    {
        'content' => [{ 'type' => 'text', 'text' => 'ok' }],
        'usage'   => { 'input_tokens' => 1, 'output_tokens' => 1 },
      },
    )
  end

  before do
    allow(UserAgent).to receive(:post) do |_url, body, _options|
      request_bodies << body
      response
    end
  end

  describe '#ask with image' do
    let(:image) do
      create(:store, :image,
             data:        Rails.root.join('spec/fixtures/files/image/ocr.png').binread,
             preferences: { 'Content-Type' => 'image/jpeg; name=image010.jpg' })
    end

    it 'sends the prepared image with the type of its content', :aggregate_failures do
      ai_provider.ask(prompt_system: '', prompt_user: 'Extract text', prompt_image: image)

      source = request_bodies.first.dig(:messages, 0, :content, 1, :source)

      expect(source[:media_type]).to eq('image/png')
      expect(source[:data]).to eq(AI::PromptImage.new(image.content).base64)
    end
  end
end
