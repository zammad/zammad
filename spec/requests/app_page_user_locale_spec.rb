# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'User locale of the app page', type: :request do
  let(:locale) { response.parsed_body.at_css('meta[name="user-locale"]')&.[]('content') }

  # The specs run without the built frontend, so its files cannot be looked up.
  before do
    allow(ViteRuby.instance.manifest).to receive(:resolve_entries).and_return({ scripts: [], imports: [], stylesheets: [] })
  end

  shared_examples 'naming no locale' do |app|
    it 'names no locale', :aggregate_failures do
      get "/#{app}"

      expect(response).to have_http_status(:ok)
      expect(locale).to be_nil
    end
  end

  %w[desktop mobile].each do |app|
    describe "of the #{app} app" do
      context 'with a session' do
        let(:user) { create(:agent, preferences: { locale: 'de-de' }) }

        before { authenticated_as(user, via: :browser) }

        it 'names the locale of the user' do
          get "/#{app}"

          expect(locale).to eq('de-de')
        end

        context 'when the user has no locale' do
          let(:user) { create(:agent, preferences: {}) }

          it_behaves_like 'naming no locale', app
        end

        context 'when the locale of the user is not a locale code' do
          let(:user) { create(:agent, preferences: { locale: { 'de-de' => true } }) }

          it_behaves_like 'naming no locale', app
        end

        context 'when the locale of the user is not active' do
          before { Locale.find_by(locale: 'de-de').update!(active: false) }

          it_behaves_like 'naming no locale', app
        end
      end

      context 'without a session' do
        it_behaves_like 'naming no locale', app
      end
    end
  end
end
