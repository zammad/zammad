# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Channel::Filter::BounceDeliveryPermanentFailed, type: :channel_filter do
  describe 'Notification loops because mail bouncing timeouts do not apply to users in system notifications #5428', performs_jobs: true, sends_notification_emails: true do
    let(:random_agent) { create(:agent, groups: [Group.first]) }
    let(:dead_agent)   { create(:agent, email: 'not_existing@znuny.com', groups: [Group.first]) }
    let(:ticket)       { create(:ticket, number: '10010', owner: dead_agent, group: Group.first) }
    let(:failed_eml)   { Rails.root.join('test/data/mail/mail033-undelivered-mail-returned-to-sender-notification.box').read.sub('1.4.5f4fd063-f69b-4e64-a92d-5e7128bd6682', "#{ticket.id}.#{dead_agent.id}.5f4fd063-f69b-4e64-a92d-5e7128bd6682") }

    context 'when match' do
      before do
        travel_to Time.zone.parse('Sun, 29 Aug 2015 16:56:00 +0200')
        ticket
        TransactionDispatcher.commit
        perform_enqueued_jobs
        travel_to Time.zone.parse('Sun, 30 Aug 2015 16:56:00 +0200') # does match with history
      end

      it 'does find the agent based on the system notifications and disables him for mail delivery', :aggregate_failures do
        UserInfo.current_user_id = random_agent.id

        check_notification do
          ticket.update!(priority: Ticket::Priority.find_by(name: '3 high'))
          TransactionDispatcher.commit
          perform_enqueued_jobs

          sent(
            template: 'ticket_update',
            user:     dead_agent,
          )
        end
        travel_back

        mail = Channel::EmailParser.new.parse(failed_eml, allow_missing_attribute_exceptions: true | false)
        filter(mail)
        expect(dead_agent.reload.preferences[:mail_delivery_failed]).to be(true)
        expect(dead_agent.reload.preferences[:mail_delivery_failed_data]).to be_present

        check_notification do
          ticket.update!(priority: Ticket::Priority.find_by(name: '1 low'))
          TransactionDispatcher.commit
          perform_enqueued_jobs

          not_sent(
            template: 'ticket_update',
            user:     dead_agent,
          )
        end
      end
    end

    context 'when no match' do
      before do
        travel_to Time.zone.parse('Sun, 29 Aug 2015 17:56:00 +0200')
        ticket
        TransactionDispatcher.commit
        perform_enqueued_jobs
        travel_to Time.zone.parse('Sun, 30 Aug 2015 18:56:00 +0200') # does not match with history
      end

      it 'does not find the agent based on the system notifications and continues mail delivery', :aggregate_failures do
        UserInfo.current_user_id = random_agent.id

        check_notification do
          ticket.update!(priority: Ticket::Priority.find_by(name: '3 high'))
          TransactionDispatcher.commit
          perform_enqueued_jobs

          sent(
            template: 'ticket_update',
            user:     dead_agent,
          )
        end
        travel_back

        mail = Channel::EmailParser.new.parse(failed_eml, allow_missing_attribute_exceptions: true | false)
        filter(mail)
        expect(dead_agent.reload.preferences[:mail_delivery_failed]).to be_blank
        expect(dead_agent.reload.preferences[:mail_delivery_failed_data]).to be_blank

        check_notification do
          ticket.update!(priority: Ticket::Priority.find_by(name: '1 low'))
          TransactionDispatcher.commit
          perform_enqueued_jobs

          sent(
            template: 'ticket_update',
            user:     dead_agent,
          )
        end
      end
    end
  end

  describe 'recipients of the bounced article' do
    # The bounce's final recipient matches none of the users, so only the article's To and Cc decide who is flagged.
    let(:mail)           { Channel::EmailParser.new.parse(failed_eml, allow_missing_attribute_exceptions: false) }
    let(:failed_eml)     { Rails.root.join('test/data/mail/mail033-undelivered-mail-returned-to-sender.box').read }
    let(:message_id)     { '<20150830145601.30.608881@edenhofer.zammad.com>' }
    let(:first_to_user)  { create(:customer, email: 'first-to@example.com') }
    let(:second_to_user) { create(:customer, email: 'second-to@example.com') }
    let(:cc_user)        { create(:customer, email: 'cc@example.com') }
    let(:to)             { first_to_user.email }
    let(:cc)             { nil }
    let(:users)          { [first_to_user, second_to_user, cc_user] }
    let(:flagged_users)  { users.select { |user| user.reload.preferences[:mail_delivery_failed] } }

    before do
      users
      create(:ticket_article, sender_name: 'Agent', message_id:, to:, cc:)
      filter(mail)
    end

    context 'with a single recipient' do
      it 'flags the recipient' do
        expect(flagged_users).to contain_exactly(first_to_user)
      end
    end

    context 'with several To recipients' do
      let(:to) { "#{first_to_user.email}, #{second_to_user.email}" }

      it 'flags no recipient' do
        expect(flagged_users).to be_empty
      end
    end

    context 'with one To and one Cc recipient' do
      let(:cc) { cc_user.email }

      it 'flags no recipient' do
        expect(flagged_users).to be_empty
      end
    end

    context 'with several To and one Cc recipient' do
      let(:to) { "#{first_to_user.email}, #{second_to_user.email}" }
      let(:cc) { cc_user.email }

      it 'flags no recipient' do
        expect(flagged_users).to be_empty
      end
    end

    context 'with the same address in To and Cc' do
      let(:cc) { first_to_user.email }

      it 'counts the address once and flags it' do
        expect(flagged_users).to contain_exactly(first_to_user)
      end
    end

    context 'with an unparsable Cc header' do
      let(:cc)                   { '"unclosed <cc@example.com>' }
      let(:final_recipient_user) { create(:customer, email: 'not_existing@znuny.com') }
      let(:users)                { [first_to_user, second_to_user, cc_user, final_recipient_user] }

      it 'flags only the final recipient of the bounce' do
        expect(flagged_users).to contain_exactly(final_recipient_user)
      end
    end
  end

  describe 'bounce of an article whose body cannot be parsed' do
    let(:agent)         { create(:agent, email: 'gone@example.com') }
    let(:original_mail) { nested_multipart_mail(Channel::EmailParser::StructureCheck::MAX_DEPTH + 1, subject: 'Original').sub('Subject:', "Message-ID: <original@example.com>\r\nSubject:") }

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

    before do
      agent
      create(:ticket_article, :outbound_email, message_id: '<original@example.com>', to: 'gone@example.com')
    end

    it 'disables mail delivery to the recipient, read from the headers of the bounced mail only' do
      filter_parsed(bounce_mail)

      expect(agent.reload.preferences[:mail_delivery_failed]).to be(true)
    end
  end
end
