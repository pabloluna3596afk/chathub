require 'rails_helper'

RSpec.describe Labels::ContactCopyAudit do
  it 'counts only legacy label conditions that can be reviewed for switching to the contact target' do
    account = create(:account)
    create(:contact, account: account, label_list: ['private-vip'])
    condition = { attribute_key: 'labels', filter_operator: 'equal_to', values: ['private-vip'], query_operator: nil }
    create(:automation_rule, account: account, active: false, conditions: [condition])
    create(:automation_rule, account: account, conditions: [condition.merge(filter_operator: 'is_not_present', values: [])])
    create(:automation_rule, account: account, conditions: [condition.merge(attribute_key: 'contact_labels')])
    create(:automation_rule, account: account, conditions: [condition.merge(values: ['chat-only'])])
    create(:automation_rule, account: account, conditions: [], actions: [{ action_name: 'add_label', action_params: ['private-vip'] }])
    create(:automation_rule, conditions: [condition])
    before = account.automation_rules.order(:id).map(&:attributes)
    result = nil

    ActiveRecord::Base.transaction do
      ActiveRecord::Base.connection.execute('SET TRANSACTION READ ONLY')
      result = described_class.new(account).perform
    end

    expect(result[:automation_contact_condition_switch_candidates]).to eq(2)
    expect(result[:automations][:total]).to eq(5)
    expect(account.automation_rules.order(:id).map(&:attributes)).to eq(before)
    expect(result.to_json).not_to include('private-vip', 'chat-only')
  end

  it 'returns aggregate candidates per account, with no label values or personal data and no writes' do
    account = create(:account)
    user = create(:user, account: account)
    create(:contact, account: account, name: 'Private Customer', label_list: ['private-vip'])
    create(:label, account: account, title: 'private-vip')
    create(:custom_filter, account: account, user: user, name: 'Private folder', query: {
             payload: [{ attribute_key: 'labels', filter_operator: 'equal_to', values: ['private-vip'] }]
           })
    create(:custom_filter, account: account, user: user, query: {
             payload: [{ attribute_key: 'labels', filter_operator: 'is_not_present', values: [] }]
           })
    create(:custom_filter, account: create(:account), query: { labels: ['private-vip'] })
    before = [account.reload.attributes, CustomFilter.count, ActsAsTaggableOn::Tagging.count]
    result = nil

    expect do
      result = described_class.new(account).perform
    end.not_to have_enqueued_job

    expect(result[:folders]).to include(total: 2, potentially_affected: 2)
    expect(result[:account_id]).to eq(account.id)
    expect(result.to_json).not_to match(/private-vip|Private Customer|Private folder/)
    expect([account.reload.attributes, CustomFilter.count, ActsAsTaggableOn::Tagging.count]).to eq(before)
  end
end
