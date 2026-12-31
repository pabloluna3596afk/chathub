# The channel refused Captain's answer to the customer (status "failed", after the sending retries that already
# exist). The answer is not sent again: the conversation goes to a person through the normal handoff, once per
# message, only while Captain is still in charge and only when that answer is the last thing in the chat.
class Captain::Conversation::DeliveryFailureJob < ApplicationJob
  queue_as :low

  CHANNEL_KEYS = {
    'Channel::Whatsapp' => 'WHATSAPP', 'Channel::FacebookPage' => 'FACEBOOK', 'Channel::Instagram' => 'INSTAGRAM',
    'Channel::Telegram' => 'TELEGRAM', 'Channel::TwilioSms' => 'TWILIO', 'Channel::Sms' => 'SMS'
  }.freeze
  ERROR_CODE_PATTERNS = [/^\(#(\d+)\)/, /^(\d+):/, /^(\d+)\s+-/, /^(\d+),/].freeze
  LOCALES_PATH = 'app/javascript/dashboard/i18n/locale'.freeze

  def perform(message_id)
    message = Message.find_by(id: message_id)
    return unless message&.failed? && message.sender.is_a?(Captain::Assistant)

    conversation = message.conversation
    handoff = Captain::Conversation::TeamHandoff.new(
      conversation, message.sender, reason: :delivery_failed, note_values: { reason: reason_text(message, conversation.account.locale) }
    )
    handoff.perform { answer_to_customer?(message, conversation) && first_failure?(message) }
  end

  # Only the answer to the customer counts, not a template, a follow-up nudge or a private note, and only while it is
  # the last public message: a later one (delivered or not) decides on its own.
  def self.counts?(message)
    message.outgoing? && !message.private? && message.sender_type == 'Captain::Assistant' &&
      message.additional_attributes['template_params'].blank? && message.content_attributes['captain_followup'].blank?
  end

  private

  def answer_to_customer?(message, conversation)
    self.class.counts?(message) && conversation.ai_assignee == message.sender &&
      !conversation.messages.where(private: false).exists?(['id > ?', message.id])
  end

  def first_failure?(message)
    Redis::Alfred.set("captain:delivery_failure:#{message.id}", '1', nx: true, ex: 30.days.to_i)
  end

  # The same wording the team sees on the failed message in the chat.
  def reason_text(message, locale)
    raw = message.external_error.to_s
    code = ERROR_CODE_PATTERNS.filter_map { |pattern| raw.strip[pattern, 1] }.first
    channel = CHANNEL_KEYS[message.inbox.channel_type]
    translated = code && channel && send_errors(locale).dig(channel, code)
    translated || raw.presence || I18n.t('captain.notes.delivery_failed_unknown_reason', locale: locale)
  end

  def send_errors(locale)
    @send_errors ||= {}
    @send_errors[locale] ||= [locale.to_s, locale.to_s.split(/[-_]/).first, 'en'].uniq.filter_map do |candidate|
      path = Rails.root.join(LOCALES_PATH, candidate, 'chatlist.json')
      JSON.parse(File.read(path)).dig('CHAT_LIST', 'SEND_ERRORS') if File.exist?(path)
    end.first || {}
  end
end
