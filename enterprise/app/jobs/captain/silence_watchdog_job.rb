# Queued every minute by Conversations::CaptainFollowupJob. Each run looks at a limited number of conversations.
class Captain::SilenceWatchdogJob < ApplicationJob
  queue_as :medium

  def perform
    # Conversations left with an assistant their inbox no longer has, whoever spoke last.
    orphans = Captain::Conversation::OrphanRescue.candidates(Captain::Conversation::SilenceWatchdog.attended)
    orphans.each { |conversation| isolate(conversation) { Captain::Conversation::OrphanRescue.new(conversation).perform } }

    Captain::Conversation::SilenceWatchdog.waiting.each do |conversation|
      isolate(conversation) { Captain::Conversation::SilenceWatchdog.new(conversation).perform }
    end
  end

  private

  def isolate(conversation)
    yield
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
  end
end
