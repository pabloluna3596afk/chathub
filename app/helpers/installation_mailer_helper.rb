module InstallationMailerHelper
  BUTTON_COLOR = '#2781F6'.freeze
  BUTTON_STYLE = 'display:block; box-sizing:border-box; width:100%; padding:14px 24px; border-radius:6px; ' \
                 "background:#{BUTTON_COLOR}; color:#FFFFFF; font:700 19px/24px Arial,Helvetica,sans-serif; " \
                 'text-align:center; text-decoration:none;'.freeze

  def notification_html(content)
    helpers = ActionController::Base.helpers
    safe_content = helpers.sanitize(content.to_s, tags: %w[a br p strong em b i ul ol li], attributes: %w[href title])
    helpers.simple_format(safe_content, {}, sanitize: false)
  end

  def installation_email_content(content, dates = {})
    fragment = Nokogiri::HTML::DocumentFragment.parse(content.to_s)
    fragment.css('a.button').each do |button|
      button['style'] = BUTTON_STYLE
      cell = button.parent
      cell['bgcolor'] = BUTTON_COLOR
      cell['style'] = "background:#{BUTTON_COLOR}; border-radius:6px; mso-padding-alt:14px 24px;"
      table = cell.ancestors('table').first
      table['width'] = '100%'
      table['style'] = 'width:100%; margin:24px 0 8px; border-collapse:separate; border-spacing:0;'
    end
    fragment.traverse do |node|
      next unless node.text?

      dates.each { |original, formatted| node.content = node.content.gsub(original, formatted) }
    end
    fragment.to_html
  end

  def l(object, **options)
    return super unless installation_email_view? && I18n.locale.to_s == 'es' && options.empty? && object.is_a?(Date)

    InstallationMailerHelper.date_text(object)
  end

  def number_to_currency(number, options = {})
    return super unless installation_email_view? && I18n.locale.to_s == 'es' && options[:unit].to_s.strip == 'USD'

    super(number, options.merge(unit: 'USD', format: '%n %u', separator: ',', delimiter: '.', precision: 2))
  end

  def self.date_text(date)
    month = I18n.t('mailer_notifications.month_names')[date.month - 1]
    I18n.t('mailer_notifications.readable_date', day: date.day, month: month, year: date.year)
  end

  def self.metadata_dates(meta)
    return {} unless I18n.locale.to_s == 'es' && meta

    meta.slice('deletion_date', 'marked_for_deletion_at', 'deleted_at').values.compact.each_with_object({}) do |value, dates|
      match = value.to_s.match(/\A([A-Z][a-z]+ \d{1,2}, \d{4}|\d{4}-\d{2}-\d{2})(.*)\z/)
      next unless match

      dates[value] = date_text(Date.parse(match[1])) + match[2]
    end
  end

  private

  def installation_email_view?
    !controller.is_a?(ConversationReplyMailer) && controller.class.name != 'Captain::EmailVerificationMailer'
  end
end
