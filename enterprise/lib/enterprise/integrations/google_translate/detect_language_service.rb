module Enterprise::Integrations::GoogleTranslate::DetectLanguageService
  def perform
    return super unless message.conversation.auto_translate_enabled? && hook.account.translation_service == 'captain'

    Rails.logger.info("[AutoTranslate] Skipping Google language detection for conversation #{message.conversation_id}: Captain detects it")
    nil
  end
end
