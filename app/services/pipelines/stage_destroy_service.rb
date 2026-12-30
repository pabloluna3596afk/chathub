class Pipelines::StageDestroyService
  class MoveToStageRequired < ArgumentError
    attr_reader :opportunities_count

    def initialize(opportunities_count)
      @opportunities_count = opportunities_count
      super('move_to_stage_required')
    end
  end

  def initialize(stage:, move_to_stage_id: nil, user: nil)
    @stage = stage
    @move_to_stage_id = move_to_stage_id
    @user = user
  end

  def perform
    stage.account.with_lock do
      opportunities = stage.opportunities
      move_opportunities(opportunities) if opportunities.exists?
      stage.opportunities.reset
      clear_appointment_stage
      stage.destroy!
    end
  end

  private

  attr_reader :stage, :move_to_stage_id, :user

  def clear_appointment_stage
    account = stage.account
    account.update!(pipeline_appointment_stage_id: nil) if account.pipeline_appointment_stage_id == stage.id
  end

  def move_opportunities(opportunities)
    raise MoveToStageRequired, opportunities.count if move_to_stage_id.blank?

    target = stage.account.pipeline_stages.where(kind: stage.kind).find(move_to_stage_id)
    raise ArgumentError, 'invalid_target_stage' if target.id == stage.id

    opportunities.find_each do |opportunity|
      Opportunities::MoveService.new(opportunity: opportunity, stage: target, user: user,
                                     reason: 'stage_deleted', attributes: {}).perform
    end
  end
end
