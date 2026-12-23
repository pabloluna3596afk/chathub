module Reports::PanelBlockGroups
  TIME_CHARTS = %w[line bars].freeze

  private

  def grouped_points(records, range)
    return [] if %w[number meter].include?(@block[:kind])
    return [{ key: 'none', label: nil, value: measure(records), samples: records.size }] if @block[:group] == 'none'

    groups = with_empty_dates(group_rows(records), range)
    groups.sort_by { |key, _rows| group_identity(key).reverse.map(&:to_s) }.map do |key, rows|
      distinct = rows.uniq(&:id)
      identity, label = group_identity(key)
      { key: identity.to_json, label: label, value: group_value(distinct), samples: distinct.size }
    end
  end

  # Time charts show every date up to today, or up to the last record when it is later.
  def with_empty_dates(groups, range)
    group = @block[:group]
    return groups unless time_chart?

    today, last = [Time.current, range.end - 1.second].map { |time| time.in_time_zone(@timezone).to_date.iso8601 }
    latest = [today, *groups.keys].max
    date = range.begin.in_time_zone(@timezone).public_send("beginning_of_#{group}").to_date
    until date.iso8601 > last || date.iso8601 > latest
      groups[date.iso8601] = [] unless groups.key?(date.iso8601)
      date = date.advance("#{group}s": 1)
    end
    groups
  end

  def time_chart?
    TIME_CHARTS.include?(@block[:kind]) && Reports::PanelCapabilities::GRANULARITIES.include?(@block[:group])
  end

  # Nothing to add up is zero; an average or a percentage of nothing has no value.
  def group_value(records)
    records.empty? && @block[:operation] == 'sum' ? 0 : measure(records)
  end

  def group_rows(records)
    grouped = Hash.new { |hash, key| hash[key] = [] }
    records.each { |record| group_labels(record).each { |key| grouped[key] << record } }
    grouped
  end

  def group_labels(record)
    group = @block.fetch(:group)
    return [group_date(record, group)] if Reports::PanelCapabilities::GRANULARITIES.include?(group)
    return [record_conversation(record)&.inbox] if group == 'inbox'

    category_group(record, group)
  end

  def category_group(record, group)
    conversation = record_conversation(record)
    case group
    when 'agent' then [agent_for(record, conversation)]
    when 'channel' then [channel_identity(conversation&.inbox)]
    when 'tag' then record_labels(conversation || record)
    else attribute_group(record, conversation, group)
    end
  end

  def channel_identity(inbox)
    return if inbox.nil?
    # A Twilio number that carries WhatsApp is a WhatsApp channel, as in the rest of the app.
    return 'Channel::Whatsapp' if inbox.channel_type == 'Channel::TwilioSms' && inbox.channel.whatsapp?
    return inbox.channel_type unless inbox.channel_type == 'Channel::Email'

    { 'google' => 'Gmail', 'microsoft' => 'Outlook' }.fetch(inbox.channel.provider, inbox.channel_type)
  end

  def group_identity(key)
    key.is_a?(User) || key.is_a?(Inbox) ? [key.id, key.name] : [key, key]
  end

  def agent_for(record, conversation)
    return conversation.assignee if conversation

    record.assigned_agent if record.is_a?(Contact)
  end

  def record_labels(record)
    record.try(:labels)&.map(&:title).presence || [nil]
  end

  def group_date(record, group)
    record_date(record).in_time_zone(@timezone).public_send("beginning_of_#{group}").to_date.iso8601
  end

  def record_date(record)
    if @widget[:date_basis] == 'attribute'
      return parse_custom_attribute_time(record.custom_attributes[@widget.fetch(:date_attribute).delete_prefix('ca:')])
    end

    record.is_a?(CalendarEvent) && @widget[:date_basis] == 'appointment_start' ? record.start_at : record.created_at
  end

  def record_conversation(record)
    return record if record.is_a?(Conversation)

    record.conversation if record.respond_to?(:conversation)
  end

  def attribute_group(record, conversation, group)
    field = @group_attribute ||= @account.custom_attribute_definitions.find(group.delete_prefix('attribute:'))
    target = field.contact_attribute? ? record_contact(record, conversation) : conversation
    Array(target&.custom_attributes&.fetch(field.attribute_key, nil)).presence || [nil]
  end

  def record_contact(record, conversation)
    return record if record.is_a?(Contact)

    (conversation || record).contact
  end
end
