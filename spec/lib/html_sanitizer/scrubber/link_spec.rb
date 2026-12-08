# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe HtmlSanitizer::Scrubber::Link do
  let(:scrubber) { described_class.new(web_app_url_prefix: 'http://example') }

  describe('#scrubber') do
    subject(:actual) { fragment.scrub!(scrubber).to_html }

    let(:fragment) { Loofah.html5_fragment(input) }

    context 'when url as text' do
      let(:input)  { 'http://zammad.org' }
      let(:target) { '<a href="http://zammad.org" rel="nofollow noreferrer noopener" target="_blank">http://zammad.org</a>' }

      it { is_expected.to eq target }
    end

    context 'when text holds several urls, trailing punctuation and a bare scheme' do
      let(:input)  { 'See http://zammad.org, https://zammad.com/docs. Or call tel: now.' }
      let(:target) { 'See <a href="http://zammad.org" rel="nofollow noreferrer noopener" target="_blank">http://zammad.org</a>, <a href="https://zammad.com/docs" rel="nofollow noreferrer noopener" target="_blank">https://zammad.com/docs</a>. Or call tel: now.' }

      it { is_expected.to eq target }

      it 'does not call the obsolete URI.extract' do
        allow(URI).to receive(:extract).and_call_original
        actual
        expect(URI).not_to have_received(:extract)
      end
    end

    context 'when a has no href' do
      let(:input)  { '<a>link</a>' }
      let(:target) { 'link' }

      it { is_expected.to eq target }
    end

    context 'when a has title' do
      let(:input)  { '<a title="test" href="http://example.org">link</a>' }
      let(:target) { '<a title="test" href="http://example.org" rel="nofollow noreferrer noopener">link</a>' }

      it { is_expected.to eq target }
    end

    context 'when a has no title' do
      let(:input)  { '<a href="http://example.org">link</a>' }
      let(:target) { '<a href="http://example.org" rel="nofollow noreferrer noopener" title="http://example.org">link</a>' }

      it { is_expected.to eq target }
    end

    context 'when external URL' do
      let(:input)  { '<a href="http://not.example.org">link</a>' }
      let(:target) { '<a href="http://not.example.org" rel="nofollow noreferrer noopener" target="_blank" title="http://not.example.org">link</a>' }

      it { is_expected.to eq target }
    end

    context 'when URL without protocol' do
      let(:input)  { '<a href="example.org">link</a>' }
      let(:target) { '<a href="example.org">link</a>' }

      it { is_expected.to eq target }
    end

    context 'when URL without protocol and external' do
      let(:scrubber) { described_class.new(web_app_url_prefix: 'http://example', external: true) }
      let(:input)  { '<a href="example.org">link</a>' }
      let(:target) { '<a href="http://example.org" rel="nofollow noreferrer noopener" title="http://example.org">link</a>' }

      it { is_expected.to eq target }
    end

    context 'when external URL with tel protocol' do
      let(:input)  { '<a href="tel:+4930555716000">my telephone number</a>' }
      let(:target) { '<a href="tel:+4930555716000">my telephone number</a>' }

      it { is_expected.to eq target }
    end

    context 'when URL of the own system has a disposition parameter' do
      subject(:href) { fragment.scrub!(scrubber).at('a')['href'] }

      let(:url)   { "http://#{Setting.get('fqdn')}/api/v1/ticket_attachment/1/2/3" }
      let(:input) { %(<a href="#{url}?#{query}">link</a>) }

      context 'with other parameters around it' do
        let(:query) { 'view=preview&disposition=inline&sid=a+b&view=inline' }

        it { is_expected.to eq "#{url}?view=preview&disposition=attachment&sid=a+b&view=inline" }
      end

      context 'when it is given more than once' do
        let(:query) { 'disposition=attachment&disposition=inline' }

        it { is_expected.to eq "#{url}?disposition=attachment&disposition=attachment" }
      end

      context 'when its name is percent-encoded' do
        let(:query) { '%64isposition=inline' }

        it { is_expected.to eq "#{url}?disposition=attachment" }
      end

      context 'with a parameter holding bytes that are not valid UTF-8' do
        let(:query) { 'name=%FF&disposition=inline' }

        it { is_expected.to eq "#{url}?name=%FF&disposition=attachment" }
      end
    end

    context 'when URL of the own system cannot be parsed' do
      let(:input)  { %(<a href="http://#{Setting.get('fqdn')}:port/?disposition=inline">link</a>) }
      let(:target) { %(<a href="http://#{Setting.get('fqdn')}:port/?disposition=inline" rel="nofollow noreferrer noopener" target="_blank" title="http://#{Setting.get('fqdn')}:port/?disposition=inline">link</a>) }

      it { is_expected.to eq target }
    end

    context 'when URL has a scheme whose URI class raises an error of its own' do
      let(:input)  { '<a href="gid:1000">link</a>' }
      let(:target) { '<a href="gid:1000">link</a>' }

      it { is_expected.to eq target }
    end
  end
end
