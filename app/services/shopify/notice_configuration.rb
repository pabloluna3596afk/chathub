class Shopify::NoticeConfiguration
  BODY_FIELDS = %w[name order_number tracking_number tracking_url tracking_company status shipment_status].freeze
  SELECTION_SCHEMA = {
    'type' => 'object', 'additionalProperties' => false, 'required' => %w[body language name],
    'properties' => {
      'name' => { 'type' => 'string', 'minLength' => 1 }, 'language' => { 'type' => 'string', 'minLength' => 1 },
      'body' => { 'type' => 'object', 'additionalProperties' => { 'enum' => BODY_FIELDS } }
    }
  }.freeze
  SCHEMA = {
    'type' => 'object', 'additionalProperties' => false, 'required' => %w[enabled events inbox_id],
    'properties' => {
      'enabled' => { 'type' => 'boolean' }, 'inbox_id' => { 'type' => 'integer', 'minimum' => 1 },
      'events' => { 'type' => 'object', 'propertyNames' => { 'enum' => Shopify::NoticeSetting::EVENTS },
                    'additionalProperties' => SELECTION_SCHEMA }
    }
  }.freeze

  def initialize(hook, input)
    @hook = hook
    @input = input
  end

  def save!
    setting = Shopify::NoticeSetting.find_or_initialize_by(hook: @hook)
    return setting.tap { |record| record.update!(enabled: false) } if @input == { 'enabled' => false }

    invalid! unless JSONSchemer.schema(SCHEMA).valid?(@input)
    setting.assign_attributes(@input.merge('inbox' => @hook.account.inboxes.find(@input.fetch('inbox_id'))))
    validate_setting!(setting)
    setting.save!
    setting
  end

  private

  def validate_setting!(setting)
    invalid! unless setting.valid_inbox?
    invalid! if setting.enabled? && !@hook.enabled?
    invalid! if setting.enabled? && setting.events.empty?
    setting.events.each { |event, selection| validate_template!(setting.template(event), selection.fetch('body')) }
  end

  def validate_template!(template, mapping)
    invalid! unless template
    components = template.fetch('components')
    invalid! unless supported_components?(components)
    body = components.find { |item| item['type'] == 'BODY' }.fetch('text')
    invalid! unless body.scan(/\{\{(\w+)\}\}/).flatten.uniq.sort == mapping.keys.sort
  end

  def supported_components?(components)
    components.none? do |item|
      next true if item['type'] == 'HEADER' && item['format'] != 'TEXT'

      item['type'] != 'BODY' && item.to_json.match?(/\{\{.+?\}\}|FLOW|COPY_CODE/)
    end
  end

  def invalid!
    raise ActionController::BadRequest, 'Invalid Shopify notice configuration'
  end
end
