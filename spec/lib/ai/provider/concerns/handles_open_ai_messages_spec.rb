# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe AI::Provider::Concerns::HandlesOpenAIMessages do
  subject(:provider) { AI::Provider::CustomOpenAI.new(config: { url: 'http://localhost', token: 'test' }) }

  let(:prompt_image) do
    create(:store, :image,
           data:        Rails.root.join('spec/fixtures/files/image/ocr.png').binread,
           preferences: { 'Content-Type' => 'image/jpeg; name=image010.jpg' })
  end

  describe '#messages_for' do
    it 'builds the data URI from the prepared image and the type of its content' do
      messages = provider.messages_for(prompt_system: '', prompt_user: 'describe', prompt_image:)
      url = messages.last[:content].find { |c| c[:type] == 'image_url' }.dig(:image_url, :url)

      expect(url).to eq("data:image/png;base64,#{AI::PromptImage.new(prompt_image.content).base64}")
    end
  end
end
