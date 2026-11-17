# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe 'Channel::EmailParser#reprocess_failed_articles', aggregate_failures: true, type: :model do
  context 'when receiving unprocessable article' do
    before do
      allow_any_instance_of(HtmlSanitizer::Strict).to receive(:run_sanitization).and_raise(Timeout::Error, HtmlSanitizer::UNPROCESSABLE_HTML_MSG)
      parser = Channel::EmailParser.new
      begin
        parser.process({}, File.read('test/data/mail/mail001.box'))
      rescue
        # expected
      end
    end

    it 'does reprocess the unprocessable article' do
      expect(Ticket::Article.last.body).to eq(HtmlSanitizer::UNPROCESSABLE_HTML_MSG)
      allow_any_instance_of(HtmlSanitizer::Strict).to receive(:run_sanitization).and_call_original
      Channel::EmailParser.reprocess_failed_articles
      expect(Ticket::Article.last.body).not_to eq(HtmlSanitizer::UNPROCESSABLE_HTML_MSG)
    end

    it 'stores body_rendering_error in article preferences' do
      expect(Ticket::Article.last.preferences['body_rendering_error']).to be(true)
    end
  end

  context 'when the raw email of one unprocessable article exceeds the structure limits' do
    before do
      allow_any_instance_of(HtmlSanitizer::Strict).to receive(:run_sanitization).and_raise(Timeout::Error, HtmlSanitizer::UNPROCESSABLE_HTML_MSG)
      2.times do
        Channel::EmailParser.new.process({}, File.read('test/data/mail/mail001.box'))
      rescue
        # expected
      end
      allow_any_instance_of(HtmlSanitizer::Strict).to receive(:run_sanitization).and_call_original

      verified = 0
      allow_any_instance_of(Channel::EmailParser::StructureCheck).to receive(:verify!).and_wrap_original do |method|
        verified += 1
        raise Channel::EmailParser::StructureCheck::LimitExceeded, 'The email has more than 500 parts.' if verified == 1

        method.call
      end
    end

    it 'reports it and reprocesses the other articles' do
      expect { Channel::EmailParser.reprocess_failed_articles }
        .to output(%r{ERROR: Failed to reprocess the article: The email has more than 500 parts\.}).to_stdout
        .and change { Ticket::Article.where(body: HtmlSanitizer::UNPROCESSABLE_HTML_MSG).count }.from(2).to(1)
    end
  end
end
