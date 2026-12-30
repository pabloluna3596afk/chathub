require 'rails_helper'

RSpec.describe Opportunities::MoveService do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:first_stage) { create(:pipeline_stage, :new, account: account) }
  let(:next_stage) { create(:pipeline_stage, account: account, name: 'Qualified', position: 1) }
  let(:user) { create(:user, account: account) }
  let(:opportunity) { create(:opportunity, account: account, contact: contact, pipeline_stage: first_stage, assignee: user) }

  it 'records the prior stage duration and authenticated actor' do
    travel_to(3.hours.ago) { opportunity.update!(stage_entered_at: Time.current) }
    travel_to(1.hour.from_now) do
      described_class.new(opportunity: opportunity, stage: next_stage, user: user, reason: 'manual', attributes: {}).perform
    end

    expect(opportunity.reload.stage_changes.order(:id).last).to have_attributes(
      reason: 'manual', actor_type: 'user', user: user, from_stage_name: first_stage.name, to_stage_name: next_stage.name,
      seconds_in_previous_stage: be_between(14_400, 14_405)
    )
  end

  it 'clears loss details when reopening and writes one history row' do
    lost_stage = create(:pipeline_stage, :lost, account: account)
    reason = OpportunityLostReason.create!(account: account, name: 'Price')
    opportunity.update!(pipeline_stage: lost_stage, status: 'lost', closed_at: Time.current, lost_reason: reason, lost_note: 'Too costly')
    before_count = opportunity.stage_changes.count

    described_class.new(opportunity: opportunity, stage: first_stage, user: user, reason: 'reopened', attributes: {}).perform

    expect(opportunity.reload).to have_attributes(status: 'open', closed_at: nil, lost_reason: nil, lost_note: nil)
    expect(opportunity.stage_changes.count).to eq(before_count + 1)
  end

  it 'rejects reopening an already open opportunity without adding history' do
    expect do
      described_class.new(opportunity: opportunity, stage: next_stage, user: user, reason: 'reopened', attributes: {}).perform
    end.to raise_error(ArgumentError, 'opportunity_closed')
    expect(Opportunity.find_by(id: opportunity.id)&.pipeline_stage).to eq(first_stage)
    expect(OpportunityStageChange.where(opportunity_id: opportunity.id)).to be_empty
  end

  it 'reports the existing open opportunity when a different closed opportunity is reopened' do
    closed_stage = create(:pipeline_stage, :lost, account: account)
    reason = OpportunityLostReason.create!(account: account, name: 'Price')
    opportunity.update!(pipeline_stage: closed_stage, status: 'lost', closed_at: Time.current, lost_reason: reason)
    existing = create(:opportunity, account: account, contact: contact, pipeline_stage: first_stage)

    expect do
      described_class.new(opportunity: opportunity, stage: next_stage, user: user, reason: 'reopened', attributes: {}).perform
    end.to raise_error(CustomExceptions::OpenOpportunityExists) { |error| expect(error.opportunity_id).to eq(existing.id) }
  end

  it 'preserves prior stage data and skips events when an outer transaction rolls back' do
    opportunity
    next_stage
    user
    expect(Rails.configuration.dispatcher).not_to receive(:dispatch).with(Events::Types::OPPORTUNITY_UPDATED, anything, anything)

    ActiveRecord::Base.transaction do
      described_class.new(opportunity: opportunity, stage: next_stage, user: user, reason: 'manual', attributes: {}).perform
      raise ActiveRecord::Rollback
    end

    expect(opportunity.reload.pipeline_stage).to eq(first_stage)
    expect(OpportunityStageChange.where(opportunity_id: opportunity.id)).to be_empty
  end
end
