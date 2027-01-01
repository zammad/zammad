# Copyright (C) 2012-2027 Zammad Foundation, https://zammad-foundation.org/

require 'rails_helper'

RSpec.describe Channel::Filter::IdentifySessionUser, type: :channel_filter do
  let(:from_email)      { Faker::Internet.unique.email }
  let(:from_name)       { Faker::Name.unique.name }
  let(:to_email)        { Faker::Internet.unique.email }
  let(:session_user_id) { nil }

  let(:mail_hash) { Channel::EmailParser.new.parse(<<~RAW.chomp) }
    From: #{from_name} <#{from_email}>
    To: #{to_email}
    Subject: Test subject
    #{"x-zammad-session-user-id: #{session_user_id}" if session_user_id}

    Some nice text!
  RAW

  context 'when x-zammad-session-user-id is present' do
    context 'when such user exists' do
      let(:user)            { create(:user) }
      let(:session_user_id) { user.id }

      it 'uses the given user' do
        filter(mail_hash)

        expect(mail_hash[:'x-zammad-session-user-id']).to eq(user.id)
      end
    end

    context 'when such user does not exist' do
      let(:user)            { create(:user) }
      let(:session_user_id) { 123_456 }

      it 'creates a new customer based on from details' do
        filter(mail_hash)

        user_id = mail_hash[:'x-zammad-session-user-id']
        user    = User.find(user_id)
        name    = User.name_guess(from_name, from_email)

        expect(user).to have_attributes(
          email:     from_email,
          firstname: name.first,
          lastname:  name.last,
          login:     from_email,
        )
      end
    end
  end

  context 'when x-zammad-session-user-id is not present' do
    context 'when a user with FROM email exists' do
      let(:user) { create(:user, email: from_email) }

      it 'uses the given user' do
        user

        filter(mail_hash)

        expect(mail_hash[:'x-zammad-session-user-id']).to eq(user.id)
      end
    end

    context 'when a user with FROM email does not exist' do
      it 'creates a new customer' do
        filter(mail_hash)

        user_id = mail_hash[:'x-zammad-session-user-id']
        user    = User.find(user_id)
        name    = User.name_guess(from_name, from_email)

        expect(user).to have_attributes(
          email:     from_email,
          firstname: name.first,
          lastname:  name.last,
          login:     from_email,
        )
      end
    end

    context 'when the FROM address is invalid' do
      let(:from_email) { 'foo@bar@example.com' }
      let(:from_name)  { 'Foo Bar' }

      it 'creates a new customer with the address as login and no email' do
        filter(mail_hash)

        expect(User.find(mail_hash[:'x-zammad-session-user-id'])).to have_attributes(
          login:     from_email,
          email:     '',
          firstname: 'Foo',
          lastname:  'Bar',
        )
      end

      context 'when a user with the address as login exists' do
        let!(:user) { create(:customer, login: from_email, email: '') }

        it 'uses the given user' do
          filter(mail_hash)

          expect(mail_hash[:'x-zammad-session-user-id']).to eq(user.id)
        end
      end
    end

    # https://github.com/zammad/zammad/issues/6513
    context 'when the FROM address contains a quote' do
      let(:from_email) { "a'bug@example.com" }

      shared_examples 'using the existing user' do
        before { user }

        it 'uses the existing user', :aggregate_failures do
          expect { filter(mail_hash) }.not_to change(User, :count)

          expect(mail_hash[:'x-zammad-session-user-id']).to eq(user.id)
        end
      end

      context 'when a user with the address as login and email exists' do
        let(:user) { create(:customer, login: from_email, email: from_email) }

        include_examples 'using the existing user'

        context 'when a user with the address without the quote exists' do
          before { create(:customer, email: 'abug@example.com') }

          include_examples 'using the existing user'
        end

        context 'when the address is written in another case' do
          let(:mail_hash) { { from_email: "A'Bug@Example.com", from_display_name: from_name } }

          include_examples 'using the existing user'
        end
      end

      context 'when a user with the address and another login exists' do
        let(:user) { create(:customer, login: 'abug', email: from_email) }

        include_examples 'using the existing user'
      end

      context 'when a user was stored with the address as login and an email without the quote' do
        let(:user) { create(:customer, login: from_email, email: 'abug@example.com') }

        include_examples 'using the existing user'
      end

      context 'when only a user with the address without the quote exists' do
        before { create(:customer, email: 'abug@example.com') }

        it 'creates a new customer with the unchanged address', :aggregate_failures do
          expect { filter(mail_hash) }.to change(User, :count).by(1)

          expect(User.find(mail_hash[:'x-zammad-session-user-id'])).to have_attributes(login: from_email, email: from_email)
        end
      end

      context 'when no such user exists' do
        it 'creates a single customer with the unchanged address', :aggregate_failures do
          expect { 2.times { filter(mail_hash.dup) } }.to change(User, :count).by(1)

          expect(User.last).to have_attributes(login: from_email, email: from_email)
        end
      end
    end

    context 'when x-zammad-customer-login names an existing user with another address' do
      let!(:user)     { create(:customer) }
      let(:mail_hash) { { 'x-zammad-customer-login': login, from_email: from_email, from_display_name: from_name } }

      context 'with the stored login' do
        let(:login) { user.login }

        it 'uses that user', :aggregate_failures do
          expect { filter(mail_hash) }.not_to change(User, :count)

          expect(mail_hash[:'x-zammad-session-user-id']).to eq(user.id)
        end

        context 'when that user has no name' do
          let!(:user) { create(:customer, firstname: '', lastname: '', login: 'nameless', email: 'nameless@example.com') }

          it 'does not name the user after the sender' do
            filter(mail_hash)

            expect(user.reload).to have_attributes(firstname: '', lastname: '')
          end
        end
      end

      context 'with the stored login in another case' do
        let(:login) { user.login.upcase }

        it 'creates a new customer with the address as login', :aggregate_failures do
          expect { filter(mail_hash) }.to change(User, :count).by(1)

          expect(User.find(mail_hash[:'x-zammad-session-user-id'])).to have_attributes(login: from_email, email: from_email)
        end
      end
    end

    context 'when the FROM is a bare name' do
      let(:mail_hash) { Channel::EmailParser.new.parse("From: #{from_name}\nTo: #{to_email}\nSubject: Foo\n\nSome nice text!") }
      let(:from_name) { 'jdoe' }

      before { create(:agent, login: 'jdoe', email: 'john.doe@example.com') }

      %w[jdoe JDOE].each do |name|
        context "with #{name}" do
          let(:from_name) { name }

          it 'creates a customer of its own', :aggregate_failures do
            expect { filter(mail_hash) }.to change(User, :count).by(1)

            expect(User.find(mail_hash[:'x-zammad-session-user-id'])).to have_attributes(login: 'jdoe@local', email: 'jdoe@local')
          end
        end
      end

      it 'uses the same customer for a later mail' do
        later_mail_hash = mail_hash.dup

        filter(mail_hash)
        filter(later_mail_hash)

        expect(later_mail_hash[:'x-zammad-session-user-id']).to eq(mail_hash[:'x-zammad-session-user-id'])
      end

      context 'when it does not result in a valid address' do
        let(:from_name) { 'domain\\jdoe' }

        before { create(:agent, login: 'domain\\jdoe', email: 'jane.doe@example.com') }

        it 'creates a customer of its own without email', :aggregate_failures do
          expect { filter(mail_hash) }.to change(User, :count).by(1)

          expect(User.find(mail_hash[:'x-zammad-session-user-id'])).to have_attributes(login: 'domain\\jdoe@local', email: '')
        end
      end

      context 'when x-zammad-customer-login names an existing user' do
        let!(:customer) { create(:customer) }

        it 'uses that user' do
          mail_hash[:'x-zammad-customer-login'] = customer.login

          filter(mail_hash)

          expect(mail_hash[:'x-zammad-session-user-id']).to eq(customer.id)
        end
      end
    end

    context 'when the mail has no FROM' do
      let(:mail_hash) { Channel::EmailParser.new.parse(<<~RAW.chomp, allow_missing_attribute_exceptions: false) }
        To: #{to_email}
        Subject: Test subject

        Some nice text!
      RAW

      it 'uses the system account', :aggregate_failures do
        expect { filter(mail_hash) }.not_to change(User, :count)

        expect(mail_hash[:'x-zammad-session-user-id']).to eq(1)
      end
    end
  end
end
