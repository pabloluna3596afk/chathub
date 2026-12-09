class Api::V1::Accounts::Integrations::ShopifyNoticesController < Api::V1::Accounts::Integrations::BaseController
  before_action :authorize_admin
  before_action :fetch_hook, except: [:show]
  rescue_from ActionController::BadRequest, ActionController::ParameterMissing, ArgumentError, with: :invalid_input

  def show
    hook = Current.account.hooks.find_by(app_id: 'shopify')
    setting = Shopify::NoticeSetting.find_by(hook: hook)
    render json: { connected: hook&.enabled? || false, shop: hook&.reference_id, public_install_url: public_install_url,
                   config: setting&.slice('enabled', 'inbox_id', 'events') || { enabled: false, inbox_id: nil, events: {} },
                   inboxes: inboxes, exports: exports(hook) }
  end

  def update
    @hook.with_lock do
      setting = Shopify::NoticeConfiguration.new(@hook, object_param(:config)).save!
      render json: setting.slice('enabled', 'inbox_id', 'events')
    end
  end

  def deliveries
    rows = Shopify::NoticeDelivery.where(hook: @hook).order(id: :desc).limit(50)
    render json: rows.map { |row| row.slice('id', 'event', 'status', 'reason', 'occurred_at', 'message_id').merge(message_status: row.message&.status) }
  end

  def consent
    input = object_param(:consent)
    validate_consent!(input)
    @hook.with_lock do
      contact = Current.account.contacts.find(input.fetch('contact_id'))
      key = Shopify::NoticeConsent.customer_key(@hook, input.fetch('customer_id'))
      record = Shopify::NoticeConsent.find_or_initialize_by(hook: @hook, customer_key: key)
      raise ActionController::BadRequest if record.redacted?

      record.update!(contact: contact, granted: input.fetch('granted'), generation: @hook.settings.fetch('installation_generation'),
                     evidence: input.slice('source', 'occurred_at', 'purpose')
                                    .merge('recorded_by' => Current.user.id, 'phone_number' => contact.phone_number,
                                           'recorded_at' => Time.current.iso8601).to_json)
      render json: { granted: record.granted, updated_at: record.updated_at }
    end
  end

  def export
    raise ActionController::BadRequest unless params[:export_id].is_a?(String) && params[:export_id].match?(/\A[1-9]\d*\z/)

    record = Shopify::PrivacyExport.where(hook: @hook).where('expires_at > ?', Time.current).find(params[:export_id])
    response.headers['Cache-Control'] = 'no-store'
    send_data record.data, type: 'application/json', disposition: 'attachment', filename: "shopify-privacy-#{record.id}.json"
  end

  private

  def authorize_admin
    authorize :hook, :update?
    return if action_name == 'export'

    head :forbidden unless Shopify::FeatureGate.enabled?(account: Current.account)
  end

  def object_param(key)
    value = params.require(key)
    raise ActionController::BadRequest unless value.is_a?(ActionController::Parameters)

    value.to_unsafe_h
  end

  def fetch_hook
    @hook = Current.account.hooks.find_by!(app_id: 'shopify')
  end

  def inboxes
    Current.account.inboxes.where(channel_type: 'Channel::Whatsapp').includes(:channel).map do |inbox|
      { id: inbox.id, name: inbox.name, templates: Array(inbox.channel.message_templates).select { |item| item['status'].casecmp?('approved') }
                                                   .map { |item| item.slice('name', 'language', 'components') } }
    end
  end

  def exports(hook)
    Shopify::PrivacyExport.where(hook: hook).where('expires_at > ?', Time.current).order(id: :desc).limit(20).map do |record|
      record.slice('id', 'created_at', 'expires_at')
    end
  end

  def public_install_url
    value = GlobalConfigService.load('SHOPIFY_APP_STORE_URL', '')
    return value if value.match?(%r{\Ahttps://apps\.shopify\.com/[a-z0-9-]+\z})

    client_id = GlobalConfigService.load('SHOPIFY_CLIENT_ID', '')
    return if client_id.blank?

    "https://admin.shopify.com/services/install?#{URI.encode_www_form(client_id: client_id)}"
  end

  def validate_consent!(input)
    allowed = %w[contact_id customer_id granted source occurred_at purpose]
    raise ActionController::BadRequest unless (input.keys - allowed).empty? && input['contact_id'].is_a?(Integer)
    raise ActionController::BadRequest unless input['customer_id'].is_a?(String) && input['customer_id'].match?(%r{\Agid://shopify/Customer/[1-9]\d*\z})
    raise ActionController::BadRequest unless [true, false].include?(input['granted'])
    return unless input['granted']

    raise ActionController::BadRequest unless input['purpose'] == Shopify::NoticeConsent::PURPOSE
    raise ActionController::BadRequest unless input['source'].is_a?(String) && input['source'].length.between?(1, 500)
    raise ActionController::BadRequest unless input['occurred_at'].is_a?(String) && Time.iso8601(input['occurred_at']) <= Time.current
  end

  def invalid_input
    render json: { error: 'Invalid Shopify notice parameters' }, status: :unprocessable_entity
  end
end
