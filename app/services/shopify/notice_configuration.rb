class Shopify::NoticeConfiguration
  BODY_FIELDS = %w[name order_number tracking_number tracking_url tracking_company status shipment_status].freeze

  def initialize(hook, input)
    @hook = hook
    @input = input
  end

  def save!
    if @input == { 'enabled' => false }
      setting = Shopify::NoticeSetting.find_or_initialize_by(hook: @hook)
      setting.update!(enabled: false)
      return setting
    end

    invalid! unless @input.keys.sort == %w[enabled events inbox_id] && [true, false].include?(@input['enabled'])
    invalid! unless @input['inbox_id'].is_a?(Integer) && @input['events'].is_a?(Hash)
    inbox = @hook.account.inboxes.find(@input['inbox_id'])
    invalid! unless inbox.channel_type == 'Channel::Whatsapp'
    setting = Shopify::NoticeSetting.find_or_initialize_by(hook: @hook)
    setting.assign_attributes(@input.merge('inbox' => inbox))
    invalid! unless (@input['events'].keys - Shopify::NoticeSetting::EVENTS).empty?
    @input['events'].each { |event, selection| validate_selection!(setting, event, selection) }
    invalid! if setting.enabled? && (setting.events.empty? || !@hook.enabled?)
    setting.save!
    setting
  end

  private

  def validate_selection!(setting, event, selection)
    invalid! unless selection.is_a?(Hash) && selection.keys.sort == %w[body language name]
    invalid! unless %w[name language].all? { |key| selection[key].is_a?(String) && selection[key].present? }
    mapping = selection['body']
    invalid! unless mapping.is_a?(Hash) && mapping.values.all? { |value| BODY_FIELDS.include?(value) }
    template = setting.template(event)
    invalid! unless template
    components = template.fetch('components')
    invalid! if components.any? { |item| item['type'] == 'HEADER' && item['format'] != 'TEXT' }
    invalid! if components.any? { |item| item['type'] != 'BODY' && item.to_json.match?(/\{\{.+?\}\}|FLOW|COPY_CODE/) }
    body = components.find { |item| item['type'] == 'BODY' }.fetch('text')
    invalid! unless body.scan(/\{\{(\w+)\}\}/).flatten.uniq.sort == mapping.keys.sort
  end

  def invalid!
    raise ActionController::BadRequest, 'Invalid Shopify notice configuration'
  end
end
