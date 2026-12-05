# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Whatsapp::Webhook::Message
  include Mixin::RequiredSubPaths

  AUTHORIZATION_PROVIDER = 'whatsapp'.freeze

  attr_reader :data, :channel, :user, :ticket, :article

  def initialize(data:, channel:)
    @data = data
    @channel = channel
  end

  def process
    # Meta delivers a message again when it gets no answer in time.
    return if processed?

    @user = create_or_update_user

    UserInfo.current_user_id = user.id
    @ticket = create_or_update_ticket
    @article = create_or_update_article

    schedule_reminder_job
  end

  private

  def processed?
    Ticket::Article.exists?(message_id_md5: Digest::MD5.hexdigest(message_id))
  end

  def message_id
    data[:entry].first[:changes].first[:value][:messages].first[:id]
  end

  def attachment?
    false
  end

  def attachment
    raise NotImplementedError
  end

  def body
    raise NotImplementedError
  end

  def content_type
    raise NotImplementedError
  end

  def create_or_update_user
    user = user_by_bsuid || (phone.present? && User.by_mobile(number: "+#{phone}")) || create_user
    link_bsuid(user:)
    add_phone(user:)

    user
  end

  # A customer first known by the BSUID only may share the phone number later on.
  #   It is added if the customer has none yet and no other user owns it.
  def add_phone(user:)
    return if phone.blank? || user.mobile.present? || !user.persisted?

    mobile = "+#{phone}"

    if User.by_mobile(number: mobile).present?
      Rails.logger.info { "WhatsApp: the phone number of user #{user.id} is not added, it already belongs to another user." }
      return
    end

    user.update!(mobile:)
  end

  def user_by_bsuid
    return if bsuid.blank?

    Authorization.find_by(provider: AUTHORIZATION_PROVIDER, uid: bsuid)&.user
  end

  def link_bsuid(user:)
    return if bsuid.blank? || !user.persisted?

    authorization = Authorization.find_or_initialize_by(provider: AUTHORIZATION_PROVIDER, uid: bsuid)
    authorization.update!(user_id: user.id, username: username.presence)
  end

  def display_identifier
    @user.mobile.presence || username.presence || bsuid
  end

  def display_name
    "#{profile_name} (#{display_identifier})"
  end

  def create_or_update_ticket
    ticket = find_ticket
    return update_ticket(ticket:) if ticket.present?

    create_ticket
  end

  def create_ticket
    title = Translation.translate(Setting.get('locale_default') || 'en-us', __('%s via WhatsApp'), display_name)

    Ticket.create!(
      group_id:    @channel.group_id,
      title:,
      state_id:    Ticket::State.find_by(default_create: true).id,
      priority_id: Ticket::Priority.find_by(default_create: true).id,
      customer_id: @user.id,
      preferences: {
        channel_id:   @channel.id,
        channel_area: @channel.area,
        whatsapp:     ticket_preferences,
      },
    )
  end

  def update_ticket(ticket:)
    new_state_id = ticket.state_id == default_create_ticket_state.id ? ticket.state_id : default_follow_up_ticket_state.id

    preferences = ticket.preferences
    preferences[:whatsapp] ||= {}
    preferences[:whatsapp][:timestamp_incoming] = @data[:entry].first[:changes].first[:value][:messages].first[:timestamp]

    ticket.update!(
      preferences:,
      state_id:    new_state_id,
    )

    ticket
  end

  def find_ticket
    state_ids        = Ticket::State.by_category_ids(:resolved)
    possible_tickets = Ticket.where(customer_id: @user.id).where.not(state_id: state_ids).reorder(:updated_at)

    possible_tickets.find_each.find { |possible_ticket| possible_ticket.preferences[:channel_id] == @channel.id }
  end

  def default_create_ticket_state
    Ticket::State.find_by(default_create: true)
  end

  def default_follow_up_ticket_state
    Ticket::State.find_by(default_follow_up: true)
  end

  def create_or_update_article
    # Editing messages results in being an unsupported type in the Cloud API. Nothing to do here!

    create_article
  end

  def create_article
    is_first_article = @ticket.articles.none?

    article = Ticket::Article.create!(
      ticket_id:    @ticket.id,
      type_id:      Ticket::Article::Type.lookup(name: 'whatsapp message').id,
      sender_id:    Ticket::Article::Sender.lookup(name: 'Customer').id,
      from:         display_name,
      to:           "#{@channel.options[:name]} (#{@channel.options[:phone_number]})",
      message_id:   article_preferences[:message_id],
      internal:     false,
      body:         body,
      content_type: content_type,
      preferences:  {
        whatsapp: article_preferences,
      },
    )

    create_attachment(article: article) if attachment?

    create_welcome_article if is_first_article

    article
  end

  def create_attachment(article:)
    data, filename, mime_type = attachment

    Store.create!(
      object:      'Ticket::Article',
      o_id:        article.id,
      data:        data,
      filename:    filename,
      preferences: {
        'Mime-Type' => mime_type,
      },
    )
  rescue Whatsapp::Incoming::Media::InvalidMediaTypeError => e
    article.update!(
      body:     e.message,
      internal: true,
    )
  rescue => e
    # Any failure, as Meta's retry of the message finds the article and downloads nothing. An agent can download again.
    Rails.logger.error "WhatsApp media download for article #{article.id} failed: #{e.class}: #{e.message}"

    preferences = article.preferences
    preferences[:whatsapp] ||= {}
    preferences[:whatsapp][:media_error] = true
    article.update!(preferences:)
  end

  def create_welcome_article

    return if @channel.options[:welcome].blank?

    translated_welcome_message = Translation.translate(user_locale, @channel.options[:welcome])

    Ticket::Article.create!(
      ticket_id:    @ticket.id,
      type_id:      Ticket::Article::Type.lookup(name: 'whatsapp message').id,
      sender_id:    Ticket::Article::Sender.lookup(name: 'System').id,
      from:         "#{@channel.options[:name]} (#{@channel.options[:phone_number]})",
      to:           display_name,
      subject:      translated_welcome_message.truncate(100, omission: '…'),
      internal:     false,
      body:         translated_welcome_message,
      content_type: 'text/plain',
    )
  end

  def create_user
    user_data = user_info

    user_data[:active]   = true
    user_data[:role_ids] = Role.signup_role_ids

    User.create(user_data)
  end

  def user_info
    firstname, lastname = User.name_guess(profile_name)

    # Fallback to profile name if no firstname or lastname is found
    if firstname.blank? || lastname.blank?
      firstname, lastname = profile_name.split(%r{\s|\.|,|,\s}, 2)
    end

    {
      firstname: firstname&.strip,
      lastname:  lastname&.strip,
      mobile:    phone.present? ? "+#{phone}" : nil,
      login:     phone.presence || bsuid,
    }
  end

  def user_locale
    @user.preferences[:locale] || Locale.default
  end

  def profile_name
    data[:entry].first[:changes].first[:value][:contacts].first[:profile][:name]
  end

  def phone
    message_data[:from]
  end

  def bsuid
    message_data[:from_user_id] || data[:entry].first[:changes].first[:value][:contacts].first[:user_id]
  end

  def username
    data[:entry].first[:changes].first[:value][:contacts].first[:profile][:username]
  end

  def message_data
    data[:entry].first[:changes].first[:value][:messages].first
  end

  def ticket_preferences
    {
      # The BSUID and the username are only stored if WhatsApp provided them.
      from:               {
        phone_number: phone,
        display_name: profile_name,
      }.merge({ user_id: bsuid, username: username }.compact),
      timestamp_incoming: @data[:entry].first[:changes].first[:value][:messages].first[:timestamp],
    }
  end

  def article_preferences
    {
      entry_id:   @data[:entry].first[:id],
      message_id: message_id,
      type:       @data[:entry].first[:changes].first[:value][:messages].first[:type],
    }
  end

  def type
    raise NotImplementedError
  end

  def message
    @message ||= @data[:entry]
      .first[:changes]
      .first[:value][:messages]
      .first[type]
  end

  def schedule_reminder_job
    # Automatic reminders are an optional feature.
    return if !@channel.options[:reminder_active]

    # Do not schedule the job in case the service window has not been opened yet.
    timestamp_incoming = @ticket.preferences.dig(:whatsapp, :timestamp_incoming)
    return if timestamp_incoming.nil?

    # Calculate the end of the service window, based on the message timestamp.
    end_service_time = Time.zone.at(timestamp_incoming.to_i) + 24.hours
    return if end_service_time <= Time.zone.now

    # Set the reminder time to 1 hour before the service window closes and schedule a delayed job.
    reminder_time = end_service_time - 1.hour
    ScheduledWhatsappReminderJob
      .set(wait_until: reminder_time)
      .perform_later(ticket, user_locale)
  end
end
