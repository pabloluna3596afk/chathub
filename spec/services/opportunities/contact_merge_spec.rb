require 'rails_helper'

RSpec.describe Opportunities::ContactMerge do
  let(:account) { create(:account) }
  let(:base_contact) { create(:contact, account: account) }
  let(:mergee_contact) { create(:contact, account: account) }
  let(:base_stage) { create(:pipeline_stage, account: account, name: 'Base', position: 1) }
  let(:advanced_stage) { create(:pipeline_stage, account: account, name: 'Advanced', position: 3) }

  it 'preserves closed sales and keeps the more advanced open one with a merge snapshot' do
    closed_stage = create(:pipeline_stage, :won, account: account)
    closed = create(:opportunity, account: account, contact: mergee_contact, pipeline_stage: closed_stage, closed_at: Time.current)
    discarded = create(:opportunity, account: account, contact: base_contact, pipeline_stage: base_stage, amount: 125.5)
    kept = create(:opportunity, account: account, contact: mergee_contact, pipeline_stage: advanced_stage)

    described_class.new(base_contact: base_contact, mergee_contact: mergee_contact).perform

    expect(base_contact.opportunities.pluck(:id)).to contain_exactly(closed.id, kept.id)
    expect(kept.stage_changes.find_by!(reason: 'contact_merged').metadata).to include(
      'removed_opportunity_id' => discarded.id, 'removed_stage_id' => base_stage.id, 'removed_stage_name' => base_stage.name,
      'removed_amount' => '125.5', 'removed_currency' => 'USD'
    )
  end

  it 'selects open sales while locking closed sales and publishes the retained sale once' do
    account.enable_features('sales_pipeline')
    newer_closed_stage = create(:pipeline_stage, :lost, account: account)
    old_base_open = create(:opportunity, account: account, contact: base_contact, pipeline_stage: advanced_stage)
    base_closed = create(:opportunity, account: account, contact: base_contact, pipeline_stage: newer_closed_stage,
                                       status: 'lost', closed_at: Time.current,
                                       lost_reason: OpportunityLostReason.create!(account: account, name: 'Price'))
    mergee_open = create(:opportunity, account: account, contact: mergee_contact, pipeline_stage: base_stage)

    updated_ids = []
    allow(Rails.configuration.dispatcher).to receive(:dispatch) do |event, _time, payload|
      updated_ids << payload[:opportunity].id if event == Events::Types::OPPORTUNITY_UPDATED
    end

    described_class.new(base_contact: base_contact, mergee_contact: mergee_contact).perform

    expect(base_contact.opportunities.pluck(:id)).to contain_exactly(old_base_open.id, base_closed.id)
    expect(old_base_open.stage_changes.find_by!(reason: 'contact_merged').metadata).to include(
      'removed_opportunity_id' => mergee_open.id, 'removed_stage_id' => base_stage.id
    )
    expect(updated_ids.count(old_base_open.id)).to eq(1)
  end
end
