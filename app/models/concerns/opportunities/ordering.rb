module Opportunities::Ordering
  extend ActiveSupport::Concern

  SORT_COLUMNS = {
    'name' => "LOWER(NULLIF(contacts.name, ''))",
    'stage' => 'pipeline_stages.position',
    'amount' => 'opportunities.amount',
    'owner' => "LOWER(NULLIF(users.name, ''))",
    'source' => 'opportunities.source',
    'inbox' => "LOWER(NULLIF(inboxes.name, ''))",
    'status' => 'opportunities.status'
  }.freeze
  SORT_ORDERS = (%w[recent_movement oldest_movement] + SORT_COLUMNS.keys.flat_map { |key| ["#{key}_asc", "#{key}_desc"] }).freeze
  MOVEMENT_SQL = 'GREATEST(conversations.last_activity_at, opportunities.stage_entered_at)'.freeze

  class_methods do
    def ordered_for_pipeline(sort = 'recent_movement')
      key, direction = sort.split('_')
      if SORT_COLUMNS.key?(key)
        expression = "#{SORT_COLUMNS.fetch(key)} #{direction == 'asc' ? 'ASC' : 'DESC'} NULLS LAST"
      else
        direction = sort == 'oldest_movement' ? 'ASC' : 'DESC'
        expression = "CASE WHEN opportunities.status = 'open' THEN #{MOVEMENT_SQL} END #{direction} NULLS LAST"
      end
      left_joins(:contact, :pipeline_stage, :assignee, :conversation, :inbox).order(Arel.sql(expression), id: :desc)
    end
  end

  def movement_at
    [conversation&.last_activity_at, stage_entered_at].compact.max
  end
end
