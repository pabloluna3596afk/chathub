require 'rails_helper'

RSpec.describe OpportunityListener do
  let(:account) { create(:account) }
  let(:stage) { create(:pipeline_stage, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let!(:opportunity) { create(:opportunity, account: account, pipeline_stage: stage, conversation: conversation, contact: conversation.contact) }

  it 'publishes the actual chat movement so subscribed boards can reorder with the shared comparator' do
    account.enable_features!('sales_pipeline')
    message = build(:message, account: account, conversation: conversation, inbox: conversation.inbox, message_type: :activity)
    allow(Rails.configuration.dispatcher).to receive(:dispatch)
    described_class.instance.message_created(Events::Base.new(Events::Types::MESSAGE_CREATED, Time.current, message: message))
    expect(Rails.configuration.dispatcher).to have_received(:dispatch).with(
      Events::Types::OPPORTUNITY_UPDATED, anything, opportunity: opportunity, account: account
    )
  end
end
