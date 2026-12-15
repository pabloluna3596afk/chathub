class Api::V1::Accounts::Integrations::ShopifyController < Api::V1::Accounts::Integrations::BaseController
  include Shopify::IntegrationHelper
  before_action :fetch_hook, only: [:orders, :destroy]
  before_action :check_authorization, only: [:destroy]
  before_action :check_admin_authorization?, only: [:auth, :link_session, :link_preview, :link]
  before_action :authorize_orders, only: [:orders]
  before_action :validate_contact, only: [:orders]

  protect_from_forgery with: :exception, only: [:link]

  def link_session
    session[:shopify_link_user_id] = current_user.id
    render json: { csrf_token: form_authenticity_token }
  end

  def link_preview
    intent = ShopifyInstallationIntent.lookup!(params[:nonce])
    intent.verify!
    render json: { shop: intent.shop, account: { id: Current.account.id, name: Current.account.name } }
  rescue Shopify::Installation::Invalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def link
    return head :unauthorized unless session[:shopify_link_user_id] == current_user.id

    intent = ShopifyInstallationIntent.lookup!(params[:nonce])
    hook = intent.consume!(account: Current.account, user: current_user)
    render json: { shop: hook.reference_id, connected: true }
  rescue Shopify::Installation::Invalid, Shopify::Installation::Conflict, ActiveRecord::RecordNotUnique => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def auth
    shop_domain = params[:shop_domain]
    return render json: { error: 'Shop domain is required' }, status: :unprocessable_entity if shop_domain.blank?

    unless shop_domain.is_a?(String) && Shopify::ShopDomain.valid?(shop_domain) && shop_domain == Shopify::ShopDomain.normalize(shop_domain)
      return render json: { error: 'Invalid shop domain' }, status: :unprocessable_entity
    end

    unless Shopify::FeatureGate.enabled?(account: Current.account)
      return render json: { error: 'Shopify integration is disabled' },
                    status: :unprocessable_entity
    end

    state = ShopifyInstallationIntent.issue!(shop: shop_domain, account: Current.account, user: current_user)

    auth_url = "https://#{shop_domain}/admin/oauth/authorize?"
    auth_url += URI.encode_www_form(
      client_id: client_id,
      scope: REQUIRED_SCOPES.join(','),
      redirect_uri: redirect_uri,
      state: state
    )

    render json: { redirect_url: auth_url }
  end

  def orders
    customer_id = params[:customer_id]
    if (request.post? || params.key?(:customer_id)) && (!customer_id.is_a?(String) || !customer_id.match?(%r{\Agid://shopify/Customer/\d+\z}))
      return render json: { error: 'Invalid Shopify customer ID' }, status: :unprocessable_entity
    end

    lookup = Shopify::OrderLookup.new(hook: @hook, contact: contact, customer_id: customer_id, remember_customer: request.post?)
    orders = lookup.perform
    render json: { orders: orders, customer_id: lookup.selected_customer_id, order_limit: Shopify::OrderLookup::ORDER_LIMIT, order_window_days: 60 }
  rescue Shopify::OrderLookup::AmbiguousCustomer => e
    render json: { error: e.message, customer_ids: e.customer_ids, customers: e.customers }, status: :unprocessable_entity
  rescue Shopify::OrderLookup::ProviderError, Shopify::OfflineToken::Error, ShopifyAPI::Errors::HttpResponseError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def destroy
    Shopify::DisconnectionService.new(hook: @hook).perform
    head :ok
  rescue StandardError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def authorize_orders
    return head :not_found unless Shopify::FeatureGate.enabled?(account: Current.account)

    unless params[:conversation_id].to_s.match?(/\A[1-9]\d*\z/)
      return render json: { error: 'Valid conversation is required' }, status: :unprocessable_entity
    end

    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    authorize conversation, :show?
    return if conversation.contact_id == contact&.id

    render json: { error: 'Contact does not belong to this conversation' }, status: :unprocessable_entity
  end

  def redirect_uri
    "#{ENV.fetch('FRONTEND_URL', '')}/shopify/callback"
  end

  def contact
    @contact ||= Current.account.contacts.find_by(id: params[:contact_id])
  end

  def fetch_hook
    @hook = Integrations::Hook.find_by!(account: Current.account, app_id: 'shopify', status: :enabled)
  end

  def validate_contact
    return unless contact.blank? || (contact.email.blank? && contact.phone_number.blank?)

    render json: { error: 'Contact information missing' },
           status: :unprocessable_entity
  end
end
