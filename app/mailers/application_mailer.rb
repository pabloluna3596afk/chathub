class ApplicationMailer < ActionMailer::Base
  include ActionView::Helpers::SanitizeHelper

  default from: ENV.fetch('MAILER_SENDER_EMAIL', 'Chatwoot <accounts@chatwoot.com>')
  before_action { ensure_current_account(params.try(:[], :account)) }
  around_action :switch_locale
  layout 'mailer/installation'
  before_action :prepare_installation_branding,
                unless: -> { is_a?(ConversationReplyMailer) || mailer_name == 'captain/email_verification_mailer' }
  # Fetch template from Database if available
  # Order: Account Specific > Installation Specific > Fallback to file
  prepend_view_path ::EmailTemplate.resolver
  append_view_path Rails.root.join('app/views/mailers')
  helper :frontend_urls
  helper :installation_mailer
  helper do
    def global_config
      @global_config ||= GlobalConfig.get('BRAND_NAME', 'BRAND_URL')
    end
  end

  rescue_from(*ExceptionList::SMTP_EXCEPTIONS, with: :handle_smtp_exceptions)

  def smtp_config_set_or_development?
    ENV.fetch('SMTP_ADDRESS', nil).present? || Rails.env.development?
  end

  def process(action, *arguments, **)
    recipient = [params&.[](:user), *arguments].find { |argument| argument.is_a?(User) }
    @recipient_locale = recipient&.ui_settings&.[]('locale')
    super
  end

  def mail(headers = {}, &)
    headers = headers.dup
    [:subject, 'subject'].each do |key|
      headers[key] = headers[key].to_s.gsub(/[\r\n]+/, ' ') if headers[key]
    end
    super(headers, &)
  end

  private

  def handle_smtp_exceptions(message)
    Rails.logger.warn 'Failed to send Email'
    Rails.logger.error "Exception: #{message}"
  end

  def send_mail_with_liquid(*args)
    copy = notification_copy
    args.first[:subject] = copy['subject'] if copy['subject'].present?
    Rails.logger.info "Email sent mailer=#{mailer_name} action=#{action_name} account_id=#{Current.account&.id}"
    mail(*args) do |format|
      # explored sending a multipart email containing both text type and html
      # parsing the html with nokogiri will remove the links as well
      # might also remove tags like b,li etc. so lets rethink about this later
      # format.text { Nokogiri::HTML(render(layout: false)).text }
      format.html { render }
    end
  end

  def liquid_droppables
    # Merge additional objects into this in your mailer
    # liquid template handler converts these objects into drop objects
    {
      account: Current.account,
      user: @agent,
      conversation: @conversation,
      inbox: @conversation&.inbox
    }
  end

  def liquid_locals
    # expose variables you want to be exposed in liquid
    locals = {
      global_config: GlobalConfig.get('BRAND_NAME', 'BRAND_URL'),
      action_url: @action_url,
      mail_branding: @mail_branding&.merge('locale' => I18n.locale.to_s),
      email_ui: I18n.t('mailer_notifications.ui').deep_stringify_keys,
      notification_copy: notification_copy
    }
    locals[:presentation_dates] = InstallationMailerHelper.metadata_dates(@meta)

    locals.merge({ attachment_url: @attachment_url }) if @attachment_url
    locals.merge({ failed_contacts: @failed_contacts, imported_contacts: @imported_contacts })
    locals
  end

  def prepare_installation_branding
    config = GlobalConfig.get('BRAND_NAME', 'BRAND_URL', 'LOGO', 'MAILER_SUPPORT_EMAIL', 'HELP_CENTER_URL')
    logo = config['LOGO']
    logo_url = if logo == '/brand-assets/logo.svg'
                 attachments.inline['brand-logo.png'] = Rails.public_path.join('brand-assets/mailer-logo.png').binread
                 attachments['brand-logo.png'].url
               elsif logo.present?
                 URI.join(ENV.fetch('FRONTEND_URL'), logo).to_s
               end
    @mail_branding = {
      'name' => config['BRAND_NAME'], 'url' => config['BRAND_URL'],
      'logo' => logo_url, 'support_email' => config['MAILER_SUPPORT_EMAIL'],
      'help_url' => config['HELP_CENTER_URL'].presence || ENV['COPILOT_PRODUCT_GUIDE_URL'].presence,
      'locale' => I18n.locale.to_s
    }
  end

  def notification_copy
    I18n.t(
      "mailer_notifications.#{mailer_name.tr('/', '.')}.#{action_name}",
      default: {}, deep_interpolation: true,
      brand: GlobalConfig.get_value('BRAND_NAME'), account: Current.account&.name,
      user: notification_recipient_name,
      number: @conversation&.display_id, inbox: @conversation&.inbox&.sanitized_name,
      policy: @sla_policy&.name
    ).deep_stringify_keys
  end

  def notification_recipient_name
    @agent&.available_name || @user&.name || @recipient_name
  end

  def locale_from_account(account)
    return unless account

    supported_locale(account.locale)
  end

  def supported_locale(locale)
    I18n.available_locales.map(&:to_s).include?(locale) ? locale : nil
  end

  def liquid_filters
    [InstallationMailerHelper]
  end

  def ensure_current_account(account)
    Current.reset
    Current.account = account if account.present?
  end

  def switch_locale(&)
    locale = supported_locale(@recipient_locale)
    locale ||= locale_from_account(Current.account)
    locale ||= I18n.default_locale
    # ensure locale won't bleed into other requests
    # https://guides.rubyonrails.org/i18n.html#managing-the-locale-across-requests
    I18n.with_locale(locale, &)
  end
end
