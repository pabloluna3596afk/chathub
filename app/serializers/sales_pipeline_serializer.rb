class SalesPipelineSerializer
  STAGE_FIELDS = [:id, :name, :kind, :color, :position, :stale_after_days, :system_key].freeze
  REASON_FIELDS = [:id, :name, :position].freeze

  def initialize(account)
    @account = account
  end

  # opportunities: the sales the reader can see, which are the only ones counted.
  def as_json(activated:, opportunities:)
    { activated: activated, stages: stages_payload(opportunities), lost_reasons: lost_reasons_payload, settings: settings_payload }
  end

  private

  attr_reader :account

  def stages_payload(opportunities)
    counts = opportunities.group(:pipeline_stage_id).count
    account.pipeline_stages.ordered.map do |stage|
      stage.as_json(only: STAGE_FIELDS).symbolize_keys.merge(opportunities_count: counts.fetch(stage.id, 0))
    end
  end

  def lost_reasons_payload
    account.opportunity_lost_reasons.ordered.active.as_json(only: REASON_FIELDS, methods: :archived)
  end

  def settings_payload
    { auto_create_inbox_ids: account.pipeline_auto_create_inbox_ids || [],
      appointment_stage_id: account.pipeline_appointment_stage_id, reentry_days: account.pipeline_reentry_days.presence || 7 }
  end
end
