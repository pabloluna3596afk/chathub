class Api::V1::Accounts::CampaignsController < Api::V1::Accounts::BaseController
  before_action :campaign, except: [:index, :create, :preview_audience]
  before_action :check_authorization
  before_action :ensure_customer_data_download_enabled, only: [:export_recipients]
  before_action :validate_preview_mode, only: [:preview_audience]
  before_action :validate_campaign_filters, only: [:index]

  RESULTS_PER_PAGE = 25
  MAX_PREVIEW_CURSOR = (2**63) - 1
  SORT_COLUMNS = {
    'title' => 'LOWER(campaigns.title)',
    'campaign_status' => 'campaigns.campaign_status',
    'inbox' => 'LOWER(inboxes.name)',
    'scheduled_at' => 'campaigns.scheduled_at',
    'audience' => "COALESCE((execution_stats->>'audience_total')::bigint, (execution_stats->>'audience')::bigint, 0)",
    'delivered' => "COALESCE((execution_stats->>'delivered')::bigint, 0) + COALESCE((execution_stats->>'read')::bigint, 0)"
  }.freeze

  def index
    response.set_header(
      'X-WhatsApp-Total-Count',
      Current.account.campaigns.one_off.joins(:inbox).where(inboxes: { channel_type: 'Channel::Whatsapp' }).count
    )
    @campaigns = filtered_campaigns
    return if params[:sort].nil?

    sort = params[:sort]
    unless sort.is_a?(String) && SORT_COLUMNS.key?(sort.delete_prefix('-'))
      render json: { error: 'invalid_sort' }, status: :unprocessable_entity
      return
    end

    direction = sort.start_with?('-') ? 'DESC' : 'ASC'
    column = SORT_COLUMNS.fetch(sort.delete_prefix('-'))
    @campaigns = @campaigns.joins(:inbox).includes(:inbox, :sender).order(Arel.sql("#{column} #{direction} NULLS LAST, campaigns.id ASC"))
  end

  def show; end

  def create
    @campaign = Current.account.campaigns.build(campaign_params)
    validate_schedule!
    @campaign.save!
  end

  def update
    @campaign.assign_attributes(campaign_params)
    validate_schedule!
    @campaign.save!
  end

  def destroy
    @campaign.destroy!
    head :ok
  end

  def preview_audience
    preview_params = preview_request_params
    inbox = Current.account.inboxes.find(preview_params[:inbox_id])
    preview_campaign = if preview_params[:campaign_id]
                         Current.account.campaigns.where(inbox_id: inbox.id).find_by!(display_id: preview_params[:campaign_id])
                       end
    render json: Campaigns::AudiencePreviewService.new(
      account: Current.account,
      inbox: inbox,
      audience: preview_params[:audience],
      campaign: preview_campaign,
      mode: @preview_mode,
      cursor: @preview_cursor,
      template_params: preview_params[:template_params]&.permit(:name, :language, processed_params: {})&.to_h
    ).perform
  end

  def export_recipients
    scope = @campaign.campaign_recipients.includes(:contact).order(id: :asc)
    scope = scope.where(status: params[:status]) if params[:status].present?
    q = params[:q].to_s.strip
    if q.present?
      scope = scope.left_joins(:contact).where(TextMatcher.new(q).any_of('campaign_recipients.phone_number', 'contacts.name'))
    end

    headers = %w[contact_name phone_number status error_code error_title error_message sent_at delivered_at read_at failed_at]
    rows = scope.map do |row|
      [
        row.contact&.name.to_s,
        row.phone_number.presence || row.contact&.phone_number.to_s,
        row.status.to_s,
        row.error_code.to_s,
        row.error_title.to_s,
        row.error_message.to_s,
        campaign_export_time(row.sent_at),
        campaign_export_time(row.delivered_at),
        campaign_export_time(row.read_at),
        campaign_export_time(row.failed_at)
      ]
    end

    export_format = params[:export_format].to_s.downcase == 'xlsx' ? 'xlsx' : 'csv'
    if export_format == 'xlsx'
      package = Axlsx::Package.new
      package.workbook.add_worksheet(name: 'Recipients') do |sheet|
        types = Array.new(headers.length, :string)
        sheet.add_row headers
        rows.each { |row| Exports::SafeCell.sheet(sheet).add_row row, types: types }
      end
      send_data(
        package.to_stream.read,
        filename: "campaign_#{@campaign.display_id}_recipients.xlsx",
        type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        disposition: 'attachment'
      )
    else
      csv = CSV.generate do |out|
        out << headers
        rows.each do |row|
          out << [Exports::SafeCell.value(row[0]), Exports::SafeCell.text(row[1]), *Exports::SafeCell.row(row[2..])]
        end
      end
      send_data(
        "\xEF\xBB\xBF#{csv}",
        filename: "campaign_#{@campaign.display_id}_recipients.csv",
        type: 'text/csv',
        disposition: 'attachment'
      )
    end
  end

  private

  def validate_campaign_filters
    statuses = params.fetch(:statuses, [])
    inbox_ids = params.fetch(:inbox_ids, [])
    valid_statuses = statuses.is_a?(Array) && (statuses - Campaign.campaign_statuses.keys).empty?
    valid_inboxes = inbox_ids.is_a?(Array) && inbox_ids.all?(/\A[1-9]\d*\z/)
    render json: { error: 'invalid_filters' }, status: :unprocessable_entity unless valid_statuses && valid_inboxes
  end

  def filtered_campaigns
    filters = { campaign_status: params[:statuses], inbox_id: params[:inbox_ids] }.compact_blank
    Current.account.campaigns.where(filters)
  end

  def preview_request_params
    params.key?(:inbox_id) ? params : params.require(:campaign)
  end

  def validate_preview_mode
    @preview_mode = preview_request_params.fetch(:preview_mode, 'full')
    unless %w[full sample count].include?(@preview_mode)
      render json: { error: 'invalid_preview_mode' }, status: :unprocessable_entity
      return
    end

    @preview_cursor = preview_request_params[:cursor]
    return if @preview_cursor.nil? || (@preview_mode == 'count' && @preview_cursor.is_a?(Integer) && @preview_cursor.between?(1, MAX_PREVIEW_CURSOR))

    render json: { error: 'invalid_preview_cursor' }, status: :unprocessable_entity
  end

  def campaign
    @campaign ||= Current.account.campaigns.find_by!(display_id: params[:id])
  end

  def campaign_export_time(value)
    return '' unless value

    zone = Integrations::GoogleCalendar::Timezone.for(Current.account)
    time = value.in_time_zone(zone)
    format = time.year == Time.current.in_time_zone(zone).year ? 'date_format' : 'date_format_with_year'
    I18n.t(
      "campaigns.#{format}", locale: Current.account.locale, day: time.day, year: time.year,
                             month: I18n.t('campaigns.months', locale: Current.account.locale)[time.month], time: time.strftime('%H:%M')
    )
  end

  def validate_schedule!
    return unless @campaign.active?
    return unless ['Twilio SMS', 'Sms', 'Whatsapp'].include?(@campaign.inbox&.inbox_type)
    return unless schedule_submitted?
    return if @campaign.scheduled_at && @campaign.scheduled_at >= 5.minutes.ago

    @campaign.errors.add(:scheduled_at, I18n.t('campaigns.errors.schedule', locale: Current.account.locale))
    raise ActiveRecord::RecordInvalid, @campaign
  end

  def schedule_submitted?
    return true if campaign_params.key?(:scheduled_at)

    @campaign.will_save_change_to_campaign_status? && @campaign.scheduled_at.present?
  end

  def campaign_params
    params.require(:campaign).permit(:title, :description, :message, :enabled, :trigger_only_during_business_hours,
                                     :inbox_id, :sender_id, :scheduled_at, :campaign_status, :color,
                                     audience: [:type, :id], trigger_rules: {}, template_params: {})
  end
end
