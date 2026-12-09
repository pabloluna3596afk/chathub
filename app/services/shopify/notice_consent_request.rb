class Shopify::NoticeConsentRequest
  SCHEMA = {
    'type' => 'object', 'additionalProperties' => false, 'required' => %w[contact_id customer_id granted],
    'properties' => {
      'contact_id' => { 'type' => 'integer', 'minimum' => 1 },
      'customer_id' => { 'type' => 'string', 'pattern' => '\Agid://shopify/Customer/[1-9][0-9]*\z' },
      'granted' => { 'type' => 'boolean' }, 'source' => { 'type' => 'string', 'minLength' => 1, 'maxLength' => 500 },
      'occurred_at' => { 'type' => 'string' }, 'purpose' => { 'const' => Shopify::NoticeConsent::PURPOSE }
    },
    'if' => { 'properties' => { 'granted' => { 'const' => true } } },
    'then' => { 'required' => %w[source occurred_at purpose] }
  }.freeze

  def initialize(hook:, input:, user:)
    @hook = hook
    @input = input
    @user = user
  end

  def save!
    validate!
    contact = @hook.account.contacts.find(@input.fetch('contact_id'))
    key = Shopify::NoticeConsent.customer_key(@hook, @input.fetch('customer_id'))
    record = Shopify::NoticeConsent.find_or_initialize_by(hook: @hook, customer_key: key)
    raise ActionController::BadRequest if record.redacted?

    record.update!(contact: contact, granted: @input.fetch('granted'), generation: @hook.settings.fetch('installation_generation'),
                   evidence: evidence(contact, record).to_json)
    record
  end

  private

  def validate!
    raise ActionController::BadRequest unless JSONSchemer.schema(SCHEMA).valid?(@input)
    return unless @input['granted']

    raise ActionController::BadRequest if Time.iso8601(@input.fetch('occurred_at')) > Time.current
  end

  def evidence(contact, record)
    previous = record.evidence.present? ? JSON.parse(record.evidence) : {}
    details = @input['granted'] ? @input.slice('source', 'occurred_at', 'purpose') : previous
    details.merge('recorded_by' => @user.id, 'phone_number' => contact.phone_number, 'recorded_at' => Time.current.iso8601)
  end
end
