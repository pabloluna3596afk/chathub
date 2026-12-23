require 'rails_helper'

RSpec.describe Opportunity do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:stage) { create(:pipeline_stage, account: account) }

  it 'requires its contact, stage and assignee to belong to the account' do
    other_account = create(:account)
    opportunity = described_class.new(account: account, contact: create(:contact, account: other_account),
                                      pipeline_stage: stage, stage_entered_at: Time.current)

    expect(opportunity).not_to be_valid
    expect(opportunity.errors[:contact]).to be_present
  end

  it 'enforces one open opportunity per contact in the database' do
    create(:opportunity, account: account, contact: contact, pipeline_stage: stage)
    duplicate = build(:opportunity, account: account, contact: contact, pipeline_stage: stage)

    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it 'enforces one terminal stage of each kind in the database' do
    PipelineStage.create!(account: account, name: 'Won stage', kind: 'won', color: 'teal', position: 0)
    duplicate = PipelineStage.new(account: account, name: 'Another won stage', kind: 'won', color: 'teal', position: 1)

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:kind]).to be_present
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it 'requires an assignee from this account and a conversation for this contact' do
    other_account = create(:account)
    assignee = create(:user, account: other_account)
    other_contact = create(:contact, account: account)
    conversation = create(:conversation, account: account, contact: other_contact)
    opportunity = described_class.new(account: account, contact: contact, pipeline_stage: stage,
                                      assignee: assignee, conversation: conversation, stage_entered_at: Time.current)

    expect(opportunity).not_to be_valid
    expect(opportunity.errors.attribute_names).to include(:assignee, :conversation)
  end
end
