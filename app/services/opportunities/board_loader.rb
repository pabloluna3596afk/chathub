class Opportunities::BoardLoader
  ASSOCIATIONS = [:pipeline_stage, { contact: { avatar_attachment: :blob } },
                  { assignee: { avatar_attachment: :blob } }, { conversation: :inbox }, :lost_reason].freeze

  # visible: every sale the person can see; scope: the same ones after the board filters.
  def initialize(account:, visible:, scope:, sort:)
    @account = account
    @visible = visible
    @scope = scope
    @sort = sort
    @closed_since = 30.days.ago
  end

  def perform
    counts = visible.group(:pipeline_stage_id).count
    totals = scope.where('opportunities.status = ? OR opportunities.closed_at >= ?', 'open', @closed_since)
                  .group(:pipeline_stage_id).pluck(:pipeline_stage_id, Arel.sql('COUNT(*)'), Arel.sql('SUM(opportunities.amount)'))
                  .index_by(&:first)
    payload = account.pipeline_stages.ordered.map { |stage| stage_payload(stage, counts, totals[stage.id]) }
    serialize(payload)
    payload
  end

  private

  attr_reader :account, :visible, :scope, :sort

  def stage_payload(stage, counts, totals)
    rows = scope.where(pipeline_stage_id: stage.id)
    rows = stage.kind == 'open' ? rows.where(status: 'open') : rows.where(closed_at: @closed_since..)
    { id: stage.id, name: stage.name, kind: stage.kind, color: stage.color, position: stage.position,
      stale_after_days: stage.stale_after_days, system_key: stage.system_key, opportunities_count: counts.fetch(stage.id, 0),
      count: totals ? totals[1] : 0, amount_total: (totals&.[](2) || 0).to_s,
      opportunities: rows.ordered_for_pipeline(sort).limit(25).to_a }
  end

  def serialize(payload)
    opportunities = payload.flat_map { |stage| stage[:opportunities] }
    ActiveRecord::Associations::Preloader.new(records: opportunities, associations: ASSOCIATIONS).call
    messages = Opportunities::BoardMessageLoader.load(account: account, conversation_ids: opportunities.map(&:conversation_id))
    payload.each do |stage|
      stage[:opportunities].map! { |item| OpportunitySerializer.new(item).as_json.merge(last_message: messages[item.conversation_id]) }
    end
  end
end
