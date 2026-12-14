class Reports::PanelPopulationPivotDimension < Reports::PanelPivotDimension
  attr_reader :omitted_categories

  def initialize(account:, pivot:, timezone:, date_attribute: nil)
    super(account: account, pivot: pivot, timezone_offset: 0)
    @timezone = timezone
    @date_attribute = date_attribute
  end

  def resolution_ids(event)
    ids(event.conversation)
  end

  def column_values(discovered)
    selected = super
    @omitted_categories = @pivot[:column_attribute].present? ? (discovered - selected).size : 0
    selected
  end

  private

  def date_value(conversation)
    time = if @date_attribute.present?
             ActiveSupport::TimeZone[@timezone].parse(conversation.custom_attributes.fetch(@date_attribute).to_s)
           else
             conversation.created_at
           end
    day = time.in_time_zone(@timezone).to_date
    case @pivot.fetch(:row_granularity, 'day')
    when 'week' then day.beginning_of_week(:monday).iso8601
    when 'month' then day.beginning_of_month.iso8601
    else day.iso8601
    end
  end
end
