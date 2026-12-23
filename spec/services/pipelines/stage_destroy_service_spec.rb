require 'rails_helper'

RSpec.describe Pipelines::StageDestroyService do
  let(:account) { create(:account) }
  let(:stage) { create(:pipeline_stage, account: account) }
  let(:target) { create(:pipeline_stage, account: account, name: 'Target', position: 1) }

  it 'requires a target when opportunities use the stage' do
    create(:opportunity, account: account, contact: create(:contact, account: account), pipeline_stage: stage)

    expect { described_class.new(stage: stage).perform }
      .to raise_error(described_class::MoveToStageRequired) { |error| expect(error.opportunities_count).to eq(1) }
  end

  it 'moves opportunities and writes stage_deleted history before removing the stage' do
    opportunity = create(:opportunity, account: account, contact: create(:contact, account: account), pipeline_stage: stage)

    admin = create(:user, account: account, role: :administrator)
    described_class.new(stage: stage, move_to_stage_id: target.id, user: admin).perform

    expect(opportunity.reload.pipeline_stage).to eq(target)
    expect(opportunity.stage_changes.sole).to have_attributes(reason: 'stage_deleted', from_stage_name: stage.name,
                                                              to_stage_name: target.name, actor_type: 'user', user: admin)
    expect(opportunity.stage_changes.sole.from_stage_id).to be_nil
    expect { stage.reload }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it 'clears the appointment stage setting when it points to the removed stage' do
    account.update!(pipeline_appointment_stage_id: stage.id)
    described_class.new(stage: target).perform
    expect(account.reload.pipeline_appointment_stage_id).to eq(stage.id)

    described_class.new(stage: stage).perform
    expect(account.reload.pipeline_appointment_stage_id).to be_nil
  end
end
