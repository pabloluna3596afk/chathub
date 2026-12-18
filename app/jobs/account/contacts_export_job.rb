class Account::ContactsExportJob < ApplicationJob
  queue_as :low

  EXPORT_FORMATS = %w[csv xlsx].freeze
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

  def force_text_header?(header)
    DataExports::Contacts::Rows::TEXT_FORCE_HEADERS.include?(header)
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
    if @format == 'xlsx'
      attach_xlsx(headers, rows)
    else
      attach_csv(headers, rows)
    end
  end

  def attach_csv(headers, rows)
    csv_data = CSV.generate do |csv|
      csv << headers
      rows.each do |row|
        csv << row.map.with_index do |cell, index|
          force_text_header?(headers[index]) ? Exports::SafeCell.text(cell) : Exports::SafeCell.value(cell)
        end
      end
    end
    return if csv_data.blank?

    # Prepend UTF-8 BOM so that spreadsheet applications (e.g. Excel)
    # correctly recognise the file encoding for non-ASCII characters
    # such as Arabic, Japanese, and Chinese.
    bom = "\xEF\xBB\xBF"

    @account.contacts_export.attach(
      io: StringIO.new("#{bom}#{csv_data}"),
      filename: export_filename('csv'),
      content_type: 'text/csv'
    )
  end

  def attach_xlsx(headers, rows)
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: 'Contacts') do |sheet|
      types = headers.map { |header| force_text_header?(header) ? :string : nil }
      sheet.add_row headers
      rows.each do |row|
        cells = row.map { |cell| cell.nil? ? '' : cell }
        Exports::SafeCell.sheet(sheet).add_row cells, types: types
      end
    end

    @account.contacts_export.attach(
      io: StringIO.new(package.to_stream.read),
      filename: export_filename('xlsx'),
      content_type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
    )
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
