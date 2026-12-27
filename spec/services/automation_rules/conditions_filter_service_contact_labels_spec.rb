require 'rails_helper'

RSpec.describe AutomationRules::ConditionsFilterService do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account, label_list: %w[vip partner]) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:condition) do
    { 'attribute_key' => 'contact_labels', 'filter_operator' => 'equal_to', 'values' => %w[missing vip], 'query_operator' => nil }
  end
  let(:rule) { build(:automation_rule, account: account, event_name: 'conversation_created', conditions: [condition]) }

  operator_matches = { 'equal_to' => true, 'not_equal_to' => false, 'is_present' => true, 'is_not_present' => false }

  %w[conversation_created message_created conversation_updated conversation_resolved].each do |event|
    context "when #{event}" do
      before { rule.event_name = event }

      operator_matches.each do |operator, matches|
        it "evaluates #{operator} against contact labels without copying them" do
          condition['filter_operator'] = operator
          condition['values'] = [] if operator.include?('present')
          expect(rule).to be_valid
          expect(described_class.new(rule, conversation).perform).to be(matches)
          expect(conversation.reload.label_list).to be_empty
        end
      end
    end
  end

  it 'reads labels added and removed after the conversation and contact association were loaded' do
    conversation.contact.labels.load
    expect(described_class.new(rule, conversation).perform).to be(true)
    contact.update!(label_list: ['partner'])
    expect(described_class.new(rule, conversation).perform).to be(false)
    contact.update!(label_list: ['vip'])
    expect(described_class.new(rule, conversation).perform).to be(true)
    expect(conversation.reload.label_list).to be_empty
  end

  it 'keeps contact and conversation labels independent, including other contacts and accounts' do
    conversation.update!(label_list: ['chat-only'])
    create(:contact, account: account, label_list: ['foreign'])
    create(:contact, label_list: ['foreign'])
    condition['values'] = %w[chat-only foreign]
    expect(described_class.new(rule, conversation).perform).to be(false)
    rule.conditions.first['attribute_key'] = 'labels'
    expect(described_class.new(rule, conversation).perform).to be(true)
    rule.conditions.first['values'] = ['vip']
    expect(described_class.new(rule, conversation).perform).to be(false)
  end

  { 'equal_to' => false, 'not_equal_to' => true, 'is_present' => false, 'is_not_present' => true }.each do |operator, matches|
    it "handles #{operator} for a contact without labels" do
      contact.update!(label_list: [])
      condition['filter_operator'] = operator
      condition['values'] = [] if operator.include?('present')
      expect(described_class.new(rule, conversation).perform).to be(matches)
    end
  end

  it 'combines contact and conversation labels with AND and OR and preserves SQL precedence' do
    conversation.update!(label_list: ['shipping'])
    condition['query_operator'] = 'AND'
    rule.conditions = [condition, { 'attribute_key' => 'labels', 'filter_operator' => 'equal_to', 'values' => ['shipping'] }]
    expect(described_class.new(rule, conversation).perform).to be(true)
    rule.conditions.last['values'] = ['missing']
    expect(described_class.new(rule, conversation).perform).to be(false)
    rule.conditions.first['query_operator'] = 'OR'
    expect(described_class.new(rule, conversation).perform).to be(true)
    rule.conditions.first['filter_operator'] = 'not_equal_to'
    expect(described_class.new(rule, conversation).perform).to be(false)
  end

  it 'requires a separate AND condition when both contact labels must be present' do
    condition['values'] = ['vip']
    condition['query_operator'] = 'AND'
    rule.conditions = [condition, condition.merge('values' => ['partner'], 'query_operator' => nil)]
    expect(described_class.new(rule, conversation).perform).to be(true)
    contact.update!(label_list: ['vip'])
    expect(described_class.new(rule, conversation).perform).to be(false)
  end

  it 'does not change saved conversation-label conditions during evaluation or audit' do
    rule.conditions = [condition.merge('attribute_key' => 'labels')]
    rule.save!
    original = rule.reload.attributes
    described_class.new(rule, conversation).perform
    Labels::ContactCopyAudit.new(account).perform
    expect(rule.reload.attributes).to eq(original)
  end

  ['vip', [1], [], nil, ['']].each do |values|
    it "rejects malformed equality values #{values.inspect}" do
      condition['values'] = values
      expect(rule).not_to be_valid
    end
  end

  %w[contains does_not_contain attribute_changed].each do |operator|
    it "rejects the unsupported #{operator} operator" do
      condition['filter_operator'] = operator
      expect(rule).not_to be_valid
    end
  end
end
