# Writes the sale event in the conversation. The text is stored once, so it uses the account language:
# jobs and webhooks run in the default locale.
class Opportunities::ActivityMessage
  pattr_initialize [:conversation!, :key!, :user, :values]

  def enqueue
    content, actor_name = with_account_locale do
      name = user&.name || I18n.t('conversations.system_author')
      [I18n.t("conversations.activity.opportunity.#{key}", user: name, **values.to_h), name]
    end
    ::Conversations::ActivityMessageJob.perform_later(
      conversation,
      { account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :activity,
        content: content, content_attributes: ActivityMessageNames.attributes(content, actor_name) }
    )
  end

  private

  def with_account_locale(&)
    code = conversation.account.locale.to_s
    available = I18n.available_locales.map(&:to_s)
    locale = [code, code.split('_').first].find { |candidate| available.include?(candidate) }

    locale ? I18n.with_locale(locale, &) : yield
  end
end
