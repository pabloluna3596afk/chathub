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

  def customers
    contact_id = params.require(:contact_id)
    raise ActionController::BadRequest unless contact_id.is_a?(String) && contact_id.match?(/\A[1-9]\d*\z/)

    contact = Current.account.contacts.find(contact_id)
    render json: Shopify::OrderLookup.new(hook: @hook, contact: contact).customers
  rescue Shopify::OrderLookup::ProviderError, Shopify::OfflineToken::Error, ShopifyAPI::Errors::HttpResponseError
    render json: { error: 'Shopify customer lookup unavailable' }, status: :unprocessable_entity
  end

  def deliveries
    rows = Shopify::NoticeDelivery.where(hook: @hook).order(id: :desc).limit(50)
    render json: rows.map { |row|
      row.slice('id', 'event', 'status', 'reason', 'occurred_at', 'message_id').merge(message_status: row.message&.status)
    }
  end

  def consent
    @hook.with_lock do
      record = Shopify::NoticeConsentRequest.new(hook: @hook, input: object_param(:consent), user: Current.user).save!
      render json: { granted: record.granted, updated_at: record.updated_at }
    end
  end

  def test
    render json: Shopify::NoticeTest.new(hook: @hook, input: object_param(:test)).perform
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
      templates = Array(inbox.channel.message_templates).select { |item| item['status'].casecmp?('approved') }
      { id: inbox.id, name: inbox.name, templates: templates.map { |item| item.slice('name', 'language', 'components') } }
    end
  end

  def exports(hook)
    Shopify::PrivacyExport.where(hook: hook).where('expires_at > ?', Time.current).order(id: :desc).limit(20).map do |record|
      record.slice('id', 'created_at', 'expires_at')
    end
  end

  def public_install_url
    value = GlobalConfigService.load('SHOPIFY_APP_STORE_URL', '').to_s
    return value if value.match?(%r{\Ahttps://apps\.shopify\.com/[a-z0-9-]+\z})

    client_id = GlobalConfigService.load('SHOPIFY_CLIENT_ID', '')
    return if client_id.blank?

    "https://admin.shopify.com/services/install?#{URI.encode_www_form(client_id: client_id)}"
  end

  def invalid_input
    render json: { error: 'Invalid Shopify notice parameters' }, status: :unprocessable_entity
  end
end
