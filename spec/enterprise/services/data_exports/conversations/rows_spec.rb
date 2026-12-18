require 'rails_helper'

RSpec.describe DataExports::Conversations::Rows do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account) }

  it 'keeps paid metric columns gated and revokes access to an export when its required feature is disabled' do
    account.disable_features!('sla', 'captain_integration')
    params = { data_type: 'conversations', columns: %w[display_id metrics:sla_status] }
    expect { DataExports::Conversations::Options.new(account: account, options: params).validate! }.to raise_error(DataExports::InvalidOptions)
    account.enable_features!('sla', 'customer_data_export')
    options = DataExports::Conversations::Options.new(account: account, options: params).validate!
    expect(options.required_features).to eq(['sla'])
    export = DataExport.new(account: account, initiated_by: admin, data_type: 'conversations', export_options: options.stored_options)
    context = { user: admin, account: account, account_user: admin.account_users.find_by!(account: account) }
    expect(DataExportPolicy.new(context, export).download?).to be(true)
    account.disable_features!('sla')
    expect(DataExportPolicy.new(context, export).download?).to be(false)
  end

  it 'exports only the selected conversation’s SLA values' do
    policy = create(:sla_policy, account: account, name: 'Priority SLA')
    create(:applied_sla, account: account, conversation: conversation, sla_policy: policy, sla_status: 'active')
    create(:applied_sla)
    columns = %w[display_id metrics:sla_policy_name metrics:sla_status]
    values = described_class.new(account: account, columns: columns).for_batch([conversation]).sole
    expect(values).to eq([conversation.display_id, 'Priority SLA', 'active'])
  end

  it 'uses the fork’s handoff classification and excludes pre-participation quota blocks' do
    assistant = create(:captain_assistant, account: account)
    at = Time.current.change(usec: 0)
    create(:conversation_outcome, account: account, conversation: conversation, inbox: conversation.inbox, assistant: assistant,
                                  started_at: at - 3.hours, first_captain_reply_at: at - 3.hours + 1.minute, handoff_at: at - 2.hours,
                                  handoff_reason_category: 'customer_request', ended_at: at - 1.hour)
    create(:conversation_outcome, account: account, conversation: conversation, inbox: conversation.inbox, assistant: assistant,
                                  started_at: at - 1.hour, episode_trigger: 'reopen', handoff_at: at, handoff_reason_category: 'usage_limit')
    columns = %w[display_id metrics:last_captain_handoff_at]
    expect(described_class.new(account: account, columns: columns).for_batch([conversation]).sole)
      .to eq([conversation.display_id, (at - 2.hours).utc.iso8601(6)])
  end
end
