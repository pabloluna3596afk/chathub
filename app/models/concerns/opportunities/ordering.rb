module Opportunities::Ordering
  extend ActiveSupport::Concern

  SORT_ORDERS = %w[recent_movement oldest_movement amount_desc amount_asc].freeze
  MOVEMENT_SQL = 'GREATEST(conversations.last_activity_at, opportunities.stage_entered_at)'.freeze

  class_methods do
    def ordered_for_pipeline(sort = 'recent_movement')
      expression = case sort
                   when 'oldest_movement' then "CASE WHEN opportunities.status = 'open' THEN 0 ELSE 1 END ASC, #{MOVEMENT_SQL} ASC"
                   when 'amount_desc' then 'opportunities.amount DESC NULLS LAST'
                   when 'amount_asc' then 'opportunities.amount ASC NULLS LAST'
                   else "#{MOVEMENT_SQL} DESC"
                   end
      left_joins(:conversation).order(Arel.sql(expression), id: :desc)
    end
  end

  def movement_at
    [conversation&.last_activity_at, stage_entered_at].compact.max
  end
end
