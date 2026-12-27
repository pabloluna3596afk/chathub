require 'rails_helper'

RSpec.describe Labels::ContactCopyAudit do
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
