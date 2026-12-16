# Tracks which Meta Messaging account (formerly the WABA) a WhatsApp Cloud inbox sends and syncs templates through.
module WhatsappMessagingAccount
  extend ActiveSupport::Concern

  included do
    before_save :forget_messaging_account, if: :messaging_credentials_changing?
  end

  # Sends may name the stored account only after a webhook and token permissions confirm it.
  def confirm_messaging_account(webhook_account_id)
    return unless messaging_account_confirmable?(webhook_account_id)

    api_key = provider_config['api_key']
    return unless Whatsapp::MessagingAccountAccessService.new(self, webhook_account_id).can_send?

    with_lock do
      next unless provider_config['api_key'] == api_key && messaging_account_confirmable?(webhook_account_id)

      provider_config['messaging_account_id'] = webhook_account_id.to_s
      save!(validate: false)
    end
  end

  # Meta can move a number to another Messaging account; its messages, calls and echo webhooks then name the new account in entry.id.
  def record_webhook_messaging_account(messaging_account_id)
    messaging_account_id = messaging_account_id.to_s
    return if messaging_account_id.blank? || messaging_account_id == provider_config['business_account_id'].to_s
    return if messaging_account_id == provider_config['webhook_messaging_account_id']

    with_lock do
      provider_config['webhook_messaging_account_id'] = messaging_account_id
      save!(validate: false)
    end
  end

  # Callers verify phone ownership first and refresh the inbox cache after storing the new templates.
  # The lock preserves concurrent config edits and rejects an account changed during verification.
  def adopt_webhook_messaging_account!(messaging_account_id, replacing:)
    with_lock do
      next false unless provider_config['webhook_messaging_account_id'] == messaging_account_id
      next false unless provider_config['business_account_id'] == replacing

      provider_config['business_account_id'] = provider_config.delete('webhook_messaging_account_id')
      # Templates belong to the Messaging account, so the old account's can no longer be sent.
      self.message_templates = {}
      # Skip the inbox touch: its cache refresh would share a second with the caller's and hide the new templates.
      Inbox.no_touching { save!(validate: false) }
      Rails.logger.info("[WHATSAPP] Business account switched for account #{account_id} inbox #{inbox&.id}: " \
                        "#{replacing} -> #{messaging_account_id}")
      true
    end
  end

  private

  def messaging_account_confirmable?(webhook_account_id)
    business_account_id = provider_config['business_account_id'].to_s
    business_account_id.present? &&
      business_account_id == webhook_account_id.to_s &&
      provider_config['messaging_account_id'] != business_account_id
  end

  # A new token or WABA id can reach different Messaging accounts, so the next webhook must confirm again.
  def messaging_credentials_changing?
    return false unless will_save_change_to_provider_config?

    previous_config = provider_config_in_database.to_h
    %w[api_key business_account_id].any? { |key| previous_config[key] != provider_config[key] }
  end

  def forget_messaging_account
    provider_config.delete('messaging_account_id')
  end
end
