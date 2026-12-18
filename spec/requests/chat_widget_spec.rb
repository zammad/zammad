# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Chat widget script', type: :request do
  let(:manifest) { Pathname.new(Dir.mktmpdir).join('manifest.json') }

  before do
    stub_const('ChatWidgetController::MANIFEST', manifest)
  end

  after do
    manifest.dirname.rmtree
  end

  def note_build(script)
    manifest.write({
      'app/frontend/apps/chat-widget/main.ts' => { file: script, name: 'main', isEntry: true },
    }.to_json)
  end

  context 'when the widget is built' do
    before do
      note_build('widget-3f9a1c2b.js')

      get '/chat/widget.js'
    end

    it 'redirects to the script of the build' do
      expect(response).to redirect_to('/assets/chat/widget/widget-3f9a1c2b.js')
    end

    it 'lets browsers keep the redirect for a short time only' do
      expect(response.headers['Cache-Control']).to eq('max-age=300, public')
    end

    it 'starts no session for a page view of a website' do
      expect(response.headers).not_to include('Set-Cookie', 'CSRF-Token')
    end
  end

  context 'when the widget was built again' do
    before do
      note_build('widget-3f9a1c2b.js')
      get '/chat/widget.js'

      note_build('widget-7d0e4a51.js')
      get '/chat/widget.js'
    end

    it 'redirects to the script of the new build' do
      expect(response).to redirect_to('/assets/chat/widget/widget-7d0e4a51.js')
    end
  end

  context 'when the widget is not built' do
    before do
      get '/chat/widget.js'
    end

    it 'finds nothing' do
      expect(response).to have_http_status(:not_found)
    end
  end
end
