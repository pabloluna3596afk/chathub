require 'rails_helper'

RSpec.describe Opportunities::CreateService do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:stage) { PipelineStage.create!(account: account, name: 'New', system_key: 'new', kind: 'open') }

  it 'creates the opportunity and its initial history snapshot' do
    stage
    opportunity = described_class.new(account: account, contact: contact, user: create(:user, account: account), attributes: {}).perform

    expect(opportunity).to have_attributes(status: 'open', pipeline_stage: stage)
    expect(opportunity.stage_changes.sole).to have_attributes(reason: 'created', to_stage_name: stage.name, actor_type: 'user')
  end
end
