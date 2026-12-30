require 'rails_helper'

RSpec.describe AutomationRules::ActionService do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:stage) { create(:pipeline_stage, :new, account: account) }

  describe AutomationRules::ActionValidationService do
    it 'accepts parameterless creation and a positive open stage from this account' do
      rule = build(:automation_rule, account: account, actions: [
                     { 'action_name' => 'create_opportunity', 'action_params' => [] },
                     { 'action_name' => 'move_opportunity_stage', 'action_params' => [stage.id] }
                   ])

      expect(described_class.new(rule).perform).to be_empty
    end

    it 'rejects string, foreign, and terminal stage IDs' do
      foreign_stage = create(:pipeline_stage, :new)
      won_stage = create(:pipeline_stage, :won, account: account)
      rule = build(:automation_rule, account: account, actions: [
                     { 'action_name' => 'move_opportunity_stage', 'action_params' => [stage.id.to_s] },
                     { 'action_name' => 'move_opportunity_stage', 'action_params' => [foreign_stage.id] },
                     { 'action_name' => 'move_opportunity_stage', 'action_params' => [won_stage.id] }
                   ])

      expect(described_class.new(rule).perform.size).to eq(3)
    end
  end

  describe AutomationRules::ActionService do
    let(:rule) { create(:automation_rule, account: account, conditions: [], actions: [action]) }
    let(:action) { { 'action_name' => 'create_opportunity', 'action_params' => [] } }
    let(:service) { instance_double(Opportunities::CreateService, perform: true) }

    before { account.enable_features!('sales_pipeline') }

    it 'creates through the Core service with the account rule actor and source resolver values' do
      stage
      source_resolver = instance_double(Opportunities::SourceResolver, perform: ['organic', {}])
      allow(Opportunities::SourceResolver).to receive(:new).with(conversation: conversation).and_return(source_resolver)
      allow(Opportunities::CreateService).to receive(:new).and_return(service)

      described_class.new(rule, account, conversation).perform(record_run: false)

      expect(Opportunities::CreateService).to have_received(:new).with(
        account: account,
        contact: conversation.contact,
        attributes: { conversation: conversation, assignee_id: conversation.assignee_id, pipeline_stage_id: stage.id },
        source: 'organic',
        source_details: {},
        actor_type: 'automation',
        automation_rule_id: rule.id
      ).once
    end

    it 'does not create when the contact already has an open opportunity' do
      create(:opportunity, account: account, contact: conversation.contact, pipeline_stage: stage)
      allow(Opportunities::CreateService).to receive(:new)

      described_class.new(rule, account, conversation).perform(record_run: false)

      expect(Opportunities::CreateService).not_to have_received(:new)
    end

    it 'moves an open opportunity with the configured stage and automation actor' do
      source_stage = stage
      destination = create(:pipeline_stage, account: account, position: 1)
      opportunity = create(:opportunity, account: account, contact: conversation.contact, pipeline_stage: source_stage)
      action['action_name'] = 'move_opportunity_stage'
      action['action_params'] = [destination.id]
      move_service = instance_double(Opportunities::MoveService, perform: opportunity)
      allow(Opportunities::MoveService).to receive(:new).and_return(move_service)

      described_class.new(rule, account, conversation).perform(record_run: false)

      expect(Opportunities::MoveService).to have_received(:new).with(
        opportunity: opportunity,
        stage: destination,
        reason: 'automation',
        actor_type: 'automation',
        automation_rule_id: rule.id,
        forward_only: false
      ).once
    end
  end

  describe AutomationRules::ConditionValidationService do
    it 'accepts only positive integer IDs of open stages belonging to the rule account' do
      foreign_stage = create(:pipeline_stage, :new)
      rule = build(:automation_rule, account: account, event_name: 'opportunity_stage_changed')
      rule.conditions = [{ 'attribute_key' => 'opportunity_stage', 'filter_operator' => 'equal_to', 'values' => [stage.id] }]
      expect(described_class.new(rule).perform).to be(true)

      [stage.id.to_s, foreign_stage.id, 0].each do |value|
        rule.conditions = [{ 'attribute_key' => 'opportunity_stage', 'filter_operator' => 'equal_to', 'values' => [value] }]
        expect(described_class.new(rule).perform).to be(false)
      end
    end

    it 'rejects delayed opportunity stage events' do
      rule = build(:automation_rule, account: account, event_name: 'opportunity_stage_changed', execution_delay: 10)

      expect(rule).not_to be_valid
      expect(rule.errors[:execution_delay]).to be_present
    end
  end

  describe AutomationRules::ConditionsFilterService do
    before { account.enable_features!('sales_pipeline') }

    it 'stops matching stage conditions, negative ones too, while the account has no Sales' do
      create(:opportunity, account: account, contact: conversation.contact, pipeline_stage: stage)
      account.disable_features!('sales_pipeline')

      %w[equal_to not_equal_to].each do |operator|
        rule = build(:automation_rule, account: account, event_name: 'conversation_updated', conditions: [
                       { 'attribute_key' => 'opportunity_stage', 'filter_operator' => operator, 'values' => [stage.id] }
                     ])
        expect(rule).not_to receive(:authorization_error!)
        expect(described_class.new(rule, conversation).perform).to be(false)
      end
    end

    it 'matches the contact open stage and treats no open opportunity as not_equal_to' do
      rule = build(:automation_rule, account: account, event_name: 'opportunity_stage_changed', conditions: [
                     { 'attribute_key' => 'opportunity_stage', 'filter_operator' => 'equal_to', 'values' => [stage.id] }
                   ])
      evaluator = described_class.new(rule, conversation)

      expect(evaluator.evaluate).to be(false)
      rule.conditions = [{ 'attribute_key' => 'opportunity_stage', 'filter_operator' => 'not_equal_to', 'values' => [stage.id] }]
      expect(described_class.new(rule, conversation).evaluate).to be(true)
      rule.conditions = [{ 'attribute_key' => 'opportunity_stage', 'filter_operator' => 'equal_to', 'values' => [stage.id] }]
      expect(create(:opportunity, account: account, contact: conversation.contact, pipeline_stage: stage)).to be_persisted
      expect(described_class.new(rule, conversation).evaluate).to be(true)

      rule.conditions = [{ 'attribute_key' => 'opportunity_stage', 'filter_operator' => 'not_equal_to', 'values' => [stage.id] }]
      expect(described_class.new(rule, conversation).evaluate).to be(false)
    end

    it 'keeps opportunity stage predicates in the existing AND/OR condition expression' do
      rule = build(:automation_rule, account: account, event_name: 'opportunity_stage_changed', conditions: [
                     { 'attribute_key' => 'opportunity_stage', 'filter_operator' => 'equal_to', 'values' => [stage.id],
                       'query_operator' => 'OR' },
                     { 'attribute_key' => 'status', 'filter_operator' => 'equal_to', 'values' => ['open'] }
                   ])

      expect(described_class.new(rule, conversation).evaluate).to be(true)
      rule.conditions.first['query_operator'] = 'AND'
      expect(described_class.new(rule, conversation).evaluate).to be(false)
    end
  end
end
