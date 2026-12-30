class Account::ConversationsExportJob < ApplicationJob
  queue_as :low

  EXPORT_FORMATS = DataExports::TabularWriter::CONTENT_TYPES.keys.freeze

  def perform(account_id, user_id, params = {})
    @account = Account.find(account_id)
    @account_user = @account.users.find(user_id)
    @params = params.to_h.with_indifferent_access
    @format = normalize_format(@params[:export_format])

    row_builder = DataExports::Conversations::Rows.new(account: @account, user: @account_user)
    headers = row_builder.headers
    rows = row_builder.for_batch(conversations.to_a)
    attach_export_file(headers, rows)
    broadcast_export_completed
    send_mail
  end

  private

  def normalize_format(value)
    format = value.to_s.downcase
    EXPORT_FORMATS.include?(format) ? format : 'csv'
  end

  def conversations
    if @params[:payload].present? && @params[:payload].any?
      filtered_conversations
    elsif list_filters?
      list_filtered_conversations
    else
      Conversations::PermissionFilterService.new(
        @account.conversations,
        @account_user,
        @account
      ).perform
    end
  end

  def filtered_conversations
    result = ::Conversations::FilterService.new(@params, @account_user, @account).perform
    result[:conversations].unscope(:limit, :offset)
  end

  # Reuse ConversationFinder — same query path as ConversationsController#index
  def list_filtered_conversations
    Current.account = @account
    result = ConversationFinder.new(@account_user, list_finder_params).perform
    result[:conversations].unscope(:limit, :offset)
  ensure
    Current.reset
  end

  def list_filters?
    list_finder_params.values.any?(&:present?)
  end

  def list_finder_params
    @params.slice(:inbox_id, :status, :assignee_type, :team_id, :labels, :conversation_type, :captain_tab)
  end

  def attach_export_file(headers, rows)
    Tempfile.create(['conversations-export', ".#{@format}"]) do |file|
      writer = DataExports::TabularWriter.new(io: file, headers: headers, format: @format, sheet_name: 'Conversations',
                                              text_headers: DataExports::Conversations::Rows::TEXT_FORCE_HEADERS)
      writer.append(rows)
      writer.finish
      @account.conversations_export.attach(io: file, filename: export_filename(@format), content_type: writer.content_type)
    end
  end

  def export_filename(extension)
    ExportFilename.build(account: @account, resource: 'conversaciones', extension: extension)
  end

  def broadcast_export_completed
    ActionCableBroadcastJob.perform_later(
      [@account_user.pubsub_token],
      'export.completed',
      {
        account_id: @account.id,
        resource: 'conversations',
        format: @format,
        download_url: export_file_url
      }
    )
  end

  def send_mail
    mailer = AdministratorNotifications::AccountNotificationMailer.with(account: @account)
    mailer.conversation_export_complete(export_file_url, @account_user.email)&.deliver_later
  end

  def export_file_url
    Rails.application.routes.url_helpers.rails_blob_url(@account.conversations_export)
  end
end
