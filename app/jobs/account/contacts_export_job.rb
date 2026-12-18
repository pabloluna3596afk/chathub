class Account::ContactsExportJob < ApplicationJob
  queue_as :low

  EXPORT_FORMATS = DataExports::TabularWriter::CONTENT_TYPES.keys.freeze
  LABELS_DELIMITER = DataExports::Contacts::Rows::LABELS_DELIMITER

  def perform(account_id, user_id, column_names, params)
    @account = Account.find(account_id)
    @params = (params || {}).to_h.with_indifferent_access
    Contacts::OwnerFeatureGate.validate_surface!(@account, columns: column_names, payload: @params[:payload])
    @account_user = @account.users.find(user_id)
    @format = normalize_format(@params[:export_format])

    row_builder = DataExports::Contacts::Rows.new(account: @account, columns: column_names)
    headers = row_builder.headers
    rows = row_builder.for_batch(contacts.to_a)
    attach_export_file(headers, rows)
    broadcast_export_completed
    send_mail
  end

  private

  def normalize_format(value)
    format = value.to_s.downcase
    EXPORT_FORMATS.include?(format) ? format : 'csv'
  end

  def contacts
    if @params.present? && @params[:payload].present? && @params[:payload].any?
      result = ::Contacts::FilterService.new(@account, @account_user, @params).perform
      result[:contacts]
    elsif @params[:label].present?
      @account.contacts.resolved_contacts(use_crm_v2: @account.feature_enabled?('crm_v2')).tagged_with(@params[:label], any: true)
    else
      @account.contacts.resolved_contacts(use_crm_v2: @account.feature_enabled?('crm_v2'))
    end
  end

  def attach_export_file(headers, rows)
    Tempfile.create(['contacts-export', ".#{@format}"]) do |file|
      writer = DataExports::TabularWriter.new(io: file, headers: headers, format: @format, sheet_name: 'Contacts',
                                              text_headers: DataExports::Contacts::Rows::TEXT_FORCE_HEADERS)
      writer.append(rows)
      writer.finish
      @account.contacts_export.attach(io: file, filename: export_filename(@format), content_type: writer.content_type)
    end
  end

  def export_filename(extension)
    ExportFilename.build(account: @account, resource: 'contactos', extension: extension)
  end

  def broadcast_export_completed
    ActionCableBroadcastJob.perform_later(
      [@account_user.pubsub_token],
      'export.completed',
      {
        account_id: @account.id,
        resource: 'contacts',
        format: @format,
        download_url: account_contact_export_url
      }
    )
  end

  def send_mail
    file_url = account_contact_export_url
    mailer = AdministratorNotifications::AccountNotificationMailer.with(account: @account)
    mailer.contact_export_complete(file_url, @account_user.email)&.deliver_later
  end

  def account_contact_export_url
    Rails.application.routes.url_helpers.rails_blob_url(@account.contacts_export)
  end
end
