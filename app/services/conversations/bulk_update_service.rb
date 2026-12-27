class Conversations::BulkUpdateService
  include DateRangeHelper

  def initialize(account:, user:, params:)
    @account = account
    @user = user
    @params = params
  end

  def perform
    scope = @account.conversations.where(display_id: @params[:ids])
    accessible = Conversations::PermissionFilterService.new(scope, @user, @account).perform
    conversations = accessible.index_by { |conversation| conversation.display_id.to_s }
    @params[:ids].uniq.map do |id|
      conversation = conversations[id.to_s]
      next { id: id, status: 'unavailable' } unless conversation

      update_conversation(conversation)
    end
  end

  private

  def update_conversation(conversation)
    conversation.with_lock do
      attributes = (@params[:fields] || {}).reject { |key, value| key.to_s == 'status' && value.nil? }
      attributes = attributes.merge(label_list: updated_labels(conversation)) if @params[:labels]
      attributes = attributes.merge(snoozed_until: parse_date_time(@params[:snoozed_until].to_s)) if @params[:snoozed_until]
      conversation.update!(attributes)
    end
    { id: conversation.display_id, status: 'updated' }
  rescue ActiveRecord::RecordInvalid
    errors = conversation.errors.details
    Conversations::Closure.record_blocked(conversation)
    { id: conversation.display_id, status: 'failed', errors: errors }
  end

  def updated_labels(conversation)
    (conversation.label_list - Array(@params[:labels][:remove]) + Array(@params[:labels][:add])).uniq
  end
end
