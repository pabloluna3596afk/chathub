class Calendar::ExternalNotices::Delivery
  def initialize(notice)
    @notice = notice
  end

  def perform
    @notice.with_lock do
      return unless @notice.status == 'pending'

      return @notice.update!(status: 'skipped') if empty_daily_after_refresh?
      return @notice.update!(status: 'skipped') unless deliverable?

      @template = template_for_window
      return @notice.update!(status: 'skipped', external_error: 'outside_window_without_approved_template') if @template == :unavailable

      @notice.update!(status: 'sending')
    end
    deliver
  end

  private

  # An agenda is rebuilt when it is sent, so an appointment that arrived after it was prepared is not lost.
  # A daily agenda with nothing left for today is not sent; a requested one answers that there is nothing.
  def empty_daily_after_refresh?
    return false unless %w[daily agenda].include?(@notice.kind) && @notice.calendar_event_id.nil?

    fresh = Calendar::ExternalNotices::Content.new(@notice).snapshot
    return false unless fresh.dig('values', 'date') == @notice.snapshot.dig('values', 'date')

    @notice.update!(snapshot: fresh)
    @notice.kind == 'daily' && fresh.dig('values', 'count').to_i.zero?
  end

  def deliverable?
    resource = @notice.calendar_resource.reload
    Calendar::ExternalNotices::Scheduler.eligible?(resource) && resource.external_inbox_id == @notice.inbox_id &&
      resource.phone_number == @notice.recipient && @notice.inbox.channel.is_a?(Channel::Whatsapp) &&
      @notice.inbox.channel.provider == 'whatsapp_cloud' && @notice.current?
  end

  def template_for_window
    resource = @notice.calendar_resource
    return if resource.external_last_incoming_at && resource.external_last_incoming_at > 24.hours.ago
    return :unavailable unless resource.external_paid_templates? && @notice.kind != 'agenda'
    return :unavailable unless Calendar::ExternalNotices::Templates.approved?(@notice.inbox.channel, @notice.kind)

    Calendar::ExternalNotices::Templates.parameters(@notice)
  end

  def deliver
    provider = @notice.inbox.channel.provider_service
    source_id = if @template
                  provider.send_template(@notice.recipient.delete_prefix('+'), @template, @notice)
                else
                  provider.send_message(@notice.recipient.delete_prefix('+'), @notice)
                end
    @notice.update!(source_id: source_id, status: source_id ? 'sent' : 'failed')
  rescue StandardError => e
    @notice.update!(status: 'uncertain', external_error: e.class.name)
    raise
  end
end
