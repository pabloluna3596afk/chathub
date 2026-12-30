class Campaigns::AudiencePreviewService
  pattr_initialize [:account!, :inbox!, :audience, { template_params: nil, campaign: nil, mode: 'full', cursor: nil }]

  SAMPLE_LIMIT = 20
  CONTACT_PREVIEW_LIMIT = 6
  COUNT_TTL = 30.seconds
  COUNT_BUDGET = 4.seconds
  COUNT_BATCH_SIZE = 25

  def perform
    contacts = tagged_contacts
    total = contacts.count
    with_phone = contacts.where.not(phone_number: [nil, '']).count

    result = {
      total: total,
      with_phone: with_phone,
      eligible: eligible_count(contacts, with_phone)
    }
    if template_params
      result[:delivery] = delivery_summary(contacts) unless mode == 'sample'
      result[:template_preview] = template_preview(contacts, result[:delivery]&.dig(:sample_contact_id))
      result[:template_preview][:skipped] = result[:delivery][:omissions].sum { |item| item[:count] } if result[:delivery]
    end
    result
  end

  private

  def template_preview(contacts, sample_contact_id = nil)
    preview_campaign = campaign || account.campaigns.new(inbox: inbox)
    preview = { skipped: nil, contact: nil, processed_params: nil }
    sample_contacts(contacts, sample_contact_id).each do |contact|
      rendered = Whatsapp::LiquidTemplateProcessorService.new(campaign: preview_campaign, contact: contact).process_template_params(template_params)
      next unless rendered

      preview[:contact] = { id: contact.id, name: contact.name }
      preview[:processed_params] = rendered['processed_params']
      break
    end
    preview
  end

  def sample_contacts(contacts, sample_contact_id)
    return contacts.where(id: sample_contact_id) if sample_contact_id

    dynamic = dynamic_parameters(template_params.fetch('processed_params', {})) || {}
    sample_contact_id = Rails.cache.read([delivery_cache_key(contacts, dynamic), 'sample'])
    sample_contact_id ? contacts.where(id: sample_contact_id) : contacts.order(:id).limit(SAMPLE_LIMIT)
  end

  def delivery_summary(contacts)
    dynamic = dynamic_parameters(template_params.fetch('processed_params', {})) || {}
    key = delivery_cache_key(contacts, dynamic)
    summary = Rails.cache.fetch([key, mode, cursor], expires_in: COUNT_TTL) { count_delivery(contacts, dynamic) }
    Rails.cache.write([key, 'sample'], summary[:sample_contact_id], expires_in: COUNT_TTL) if summary[:sample_contact_id]
    summary
  end

  def delivery_cache_key(contacts, dynamic)
    identities = inbox.contact_inboxes.where(contact_id: contacts.reselect(:id)).cache_key_with_version
    ['campaign-audience-e13', account, inbox, inbox.channel, campaign, campaign&.sender, contacts.cache_key_with_version,
     identities, template_params.values_at('name', 'language'), dynamic.to_json]
  end

  def dynamic_parameters(value)
    case value
    when Hash
      value.transform_values { |item| dynamic_parameters(item) }.compact.presence
    when Array
      value.map { |item| dynamic_parameters(item) }.presence
    when String
      value if value.match?(/\{\{|\{%/)
    end
  end

  def count_delivery(contacts, dynamic)
    summary = { processed: 0, receivable: 0, omissions: {}, sample_contact_id: nil, next_cursor: nil }
    remaining = cursor ? contacts.where('contacts.id > ?', cursor) : contacts
    count_batches(remaining, dynamic, summary)
    summary[:next_cursor] = nil unless remaining.exists?(['contacts.id > ?', summary[:next_cursor] || 0])
    summary.merge(omissions: summary[:omissions].values)
  end

  def count_batches(contacts, dynamic, summary)
    preview_campaign = campaign || account.campaigns.new(inbox: inbox)
    destination = Whatsapp::CampaignDestination.new(inbox: inbox)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    contacts.includes(:contact_inboxes).find_in_batches(batch_size: mode == 'count' ? COUNT_BATCH_SIZE : 1000) do |batch|
      count_batch(batch, summary, preview_campaign, destination, dynamic)
      summary[:next_cursor] = batch.last.id
      break if mode == 'count' && Process.clock_gettime(Process::CLOCK_MONOTONIC) - started >= COUNT_BUDGET
    end
  end

  def count_batch(batch, summary, preview_campaign, destination, dynamic)
    batch.each do |contact|
      field = omission_field(contact, preview_campaign, destination, dynamic)
      summary[:processed] += 1
      if field.nil?
        summary[:receivable] += 1
        summary[:sample_contact_id] ||= contact.id
      else
        record_omission(summary[:omissions], contact, field)
      end
    end
  end

  def omission_field(contact, preview_campaign, destination, dynamic)
    address, error = destination.call(contact)
    return 'destination' unless address && !error

    guard = Whatsapp::AuthenticationTemplateGuard.new(channel: inbox.channel, recipient: address, template_params: template_params)
    return 'destination' if inbox.whatsapp? && guard.error

    processor = Whatsapp::LiquidTemplateProcessorService.new(campaign: preview_campaign, contact: contact)
    return if processor.process_template_params(template_params.merge('processed_params' => dynamic))

    processor.resolution_failure.fetch(:path)
  end

  def record_omission(groups, contact, field)
    omission = groups[field] ||= { field: field, count: 0, contacts: [] }
    omission[:count] += 1
    return if omission[:contacts].length >= CONTACT_PREVIEW_LIMIT

    omission[:contacts] << { id: contact.id, name: contact.name, phone_number: contact.phone_number, email: contact.email }
  end

  def audience_label_titles
    audience_items = Array(audience)
    label_ids = audience_items.filter_map { |item| (item[:id] || item['id']).presence }
    return [] if label_ids.blank?

    account.labels.where(id: label_ids).pluck(:title)
  end

  def tagged_contacts
    titles = audience_label_titles
    return account.contacts.none if titles.blank?

    account.contacts.tagged_with(titles, any: true)
  end

  # Mirrors one-off WA/SMS send filters: contacts with a phone number.
  def eligible_count(contacts, with_phone)
    return with_phone if phone_channel?

    contacts.count
  end

  def phone_channel?
    ['Twilio SMS', 'Sms', 'Whatsapp'].include?(inbox.inbox_type)
  end
end
