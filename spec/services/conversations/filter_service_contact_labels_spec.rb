require 'rails_helper'

RSpec.describe Conversations::FilterService do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let(:contact) { create(:contact, account: account) }
  let!(:old_chat) { create(:conversation, account: account, inbox: inbox, contact: contact, status: :resolved, created_at: 2.years.ago) }
  let!(:open_chat) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:condition) { { attribute_key: 'contact_labels', filter_operator: 'equal_to', values: %w[vip partner], query_operator: nil } }
  let(:params) { { payload: [condition] }.with_indifferent_access }

  before { create(:inbox_member, user: user, inbox: inbox) }

  it 'finds old and resolved chats when the contact is tagged today, without copying or duplicating' do
    contact.update!(label_list: %w[vip partner])
    other = create(:contact, account: account, label_list: ['partner'])
    other_chat = create(:conversation, account: account, inbox: inbox, contact: other)

    result = described_class.new(params, user, account).perform

    expect(result[:conversations].map(&:id)).to contain_exactly(old_chat.id, open_chat.id, other_chat.id)
    expect(result[:count][:all_count]).to eq(3)
    expect(old_chat.reload.label_list).to be_empty
    expect(other_chat.reload.label_list).to be_empty
  end

  it 'combines contact and conversation conditions with AND' do
    contact.update!(label_list: ['vip'])
    open_chat.update!(label_list: ['appointment'])
    params[:payload][0][:query_operator] = 'AND'
    params[:payload] << { attribute_key: 'labels', filter_operator: 'equal_to', values: ['appointment'] }.with_indifferent_access

    expect(described_class.new(params, user, account).perform[:conversations].map(&:id)).to eq([open_chat.id])
  end

  it 'supports OR without allowing another inbox or account' do
    contact.update!(label_list: ['vip'])
    hidden_inbox = create(:inbox, account: account, enable_auto_assignment: false)
    create(:conversation, account: account, inbox: hidden_inbox, contact: contact)
    create(:conversation, contact: create(:contact, label_list: ['vip']))
    params[:payload][0][:query_operator] = 'OR'
    params[:payload] << { attribute_key: 'labels', filter_operator: 'equal_to', values: ['vip'] }.with_indifferent_access

    expect(described_class.new(params, user, account).perform[:conversations].map(&:id)).to contain_exactly(old_chat.id, open_chat.id)
  end

  it 'uses the latest contact labels after a saved folder is reloaded' do
    folder = create(:custom_filter, account: account, user: user, query: params)
    expect(described_class.new(folder.reload.query.with_indifferent_access, user, account).perform[:count][:all_count]).to eq(0)
    contact.update!(label_list: ['vip'])

    expect(described_class.new(folder.reload.query.with_indifferent_access, user, account).perform[:count][:all_count]).to eq(2)
    contact.update!(label_list: [])
    expect(described_class.new(folder.reload.query.with_indifferent_access, user, account).perform[:count][:all_count]).to eq(0)
  end

  %w[not_equal_to is_not_present].each do |operator|
    it "supports #{operator} on the contact rather than the chat" do
      open_chat.update!(label_list: ['vip'])
      params[:payload][0][:filter_operator] = operator

      expect(described_class.new(params, user, account).perform[:count][:all_count]).to eq(2)
      contact.update!(label_list: ['vip'])
      expect(described_class.new(params, user, account).perform[:count][:all_count]).to eq(0)
    end
  end

  it 'supports presence without values' do
    contact.update!(label_list: ['vip'])
    params[:payload][0].merge!(filter_operator: 'is_present', values: nil)

    expect(described_class.new(params, user, account).perform[:count][:all_count]).to eq(2)
  end

  it 'rejects non-string values at the filter boundary' do
    params[:payload][0][:values] = [123]

    expect { described_class.new(params, user, account).perform }.to raise_error(CustomExceptions::CustomFilter::InvalidValue)
  end

  it 'does not restore a removed chat label on a new incoming message' do
    contact.update!(label_list: ['vip'])
    open_chat.update!(label_list: ['vip'])
    open_chat.update!(label_list: [])

    create(:message, conversation: open_chat, account: account, sender: contact, message_type: :incoming)

    expect(open_chat.reload.label_list).to be_empty
    expect(contact.reload.label_list).to eq(['vip'])
    expect(create(:conversation, account: account, inbox: inbox, contact: contact).reload.label_list).to be_empty
  end
end
