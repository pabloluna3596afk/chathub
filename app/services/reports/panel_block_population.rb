module Reports::PanelBlockPopulation
  private

  def population(range)
    conversations = conversations_matching_filters_without_date
    case @block[:data_source]
    when 'conversations' then dated_population(conversations, range).includes(:assignee, :inbox, :labels)
    when 'contacts' then contacts_population(conversations, range)
    when 'messages' then messages_population(conversations, range)
    when 'appointments' then appointments_population(conversations, range)
    when 'attributes', 'calculated'
      return contacts_population(conversations, range) if @field.fetch(:entity) == 'contact'

      dated_population(conversations, range).includes(:assignee, :inbox, :labels)
    end
  end

  def contacts_population(conversations, range)
    if @block[:calculation] == 'writing_contacts'
      return @account.messages.incoming.where(private: false, created_at: range, conversation_id: conversations.reselect(:id))
                     .includes(conversation: [:assignee, :inbox, :labels])
    end
    contacts = contact_population
    contacts = contacts.where(id: conversations.reselect(:contact_id)) if conversation_filters?
    dated_population(contacts, range).includes(:assigned_agent, :labels)
  end

  def messages_population(conversations, range)
    messages = @account.messages.where(private: false, conversation_id: conversations.reselect(:id), created_at: range)
    messages = @block[:calculation] == 'incoming_messages_count' ? messages.incoming : messages.outgoing
    messages.includes(conversation: [:assignee, :inbox, :labels])
  end

  def appointments_population(conversations, range)
    appointments = @account.calendar_events.where(deleted_at: nil)
    visible_conversations = Conversations::PermissionFilterService.new(@account.conversations, @user, @account).perform
    appointments = appointments.where(conversation_id: nil).or(appointments.where(conversation_id: visible_conversations.reselect(:id)))
    appointments = if conversation_filters?
                     appointments.where(conversation_id: conversations.reselect(:id))
                   elsif contact_filters?
                     appointments.where(contact_id: filtered_contact_ids)
                   else
                     appointments
                   end
    axis = @widget[:date_basis] == 'appointment_start' ? :start_at : :created_at
    appointments.where(axis => range).includes(conversation: [:assignee, :inbox, :labels])
  end

  def dated_population(scope, range)
    return scope.where(created_at: range) unless @widget[:date_basis] == 'attribute'

    attribute_population(scope, range.begin, range.end - Rational(1, 1_000_000))
  end
end
