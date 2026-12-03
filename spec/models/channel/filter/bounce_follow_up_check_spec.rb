# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Channel::Filter::BounceFollowUpCheck, type: :channel_filter do
  let(:article)       { create(:ticket_article, message_id: '<original@example.com>') }
  let(:original_mail) { nested_multipart_mail(nesting_levels, subject: 'Original').sub('Subject:', "Message-ID: <original@example.com>\r\nSubject:") }

  let(:bounce_mail) do
    [
      'From: MAILER-DAEMON@example.com',
      'To: support@example.com',
      'Subject: Undelivered Mail Returned to Sender',
      'Content-Type: multipart/report; report-type=delivery-status; boundary="report"',
      '',
      '--report',
      'Content-Type: text/plain',
      '',
      'The mail could not be delivered.',
      '--report',
      'Content-Type: message/delivery-status',
      '',
      'Reporting-MTA: dns; mail.example.com',
      '',
      'Final-Recipient: rfc822; gone@example.com',
      'Action: failed',
      'Status: 5.1.1',
      '',
      '--report',
      'Content-Type: message/rfc822',
      '',
      original_mail,
      '--report--',
      '',
    ].join("\r\n")
  end

  before { article }

  context 'when the bounced mail is an article' do
    let(:nesting_levels) { 1 }

    it 'marks the bounce as a follow-up of its ticket' do
      expect(filter_parsed(bounce_mail)).to include('x-zammad-ticket-id': article.ticket_id)
    end
  end

  context 'when the body of the bounced mail cannot be parsed' do
    let(:nesting_levels) { Channel::EmailParser::StructureCheck::MAX_DEPTH + 1 }

    it 'marks the bounce as a follow-up of its ticket, read from the headers of the bounced mail only' do
      expect(filter_parsed(bounce_mail)).to include('x-zammad-ticket-id': article.ticket_id)
    end
  end
end
