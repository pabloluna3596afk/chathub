require 'rails_helper'

RSpec.describe Reports::PanelExecutionService do
  let(:plan) { Plan.create!(name: 'Owner blocks', slug: SecureRandom.hex(8), feature_keys: ['contact_owner']) }
  let(:account) { create(:account, plan: plan) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:owner) { create(:user, account: account, role: :agent) }
  let(:panel) { build(:saved_report_panel, account: account, created_by: admin) }
  let(:block) do
    { kind: 'bars', data_source: 'contacts', calculation: 'contacts_count', attribute_id: nil,
      operation: nil, group: 'agent', color: 'blue', goal: nil, format: 'auto', decimals: 0, auto_title: true }
  end
  let(:widget) { { id: 'owners', type: 'block', title: 'Owners', filter_scope: 'panel', date_basis: 'event', block: block } }
  let(:definition) do
    { schema_version: 2, name: 'Contact owners', timezone: 'UTC', date_preset: 'last_7_days', filters: [], widgets: [widget] }
  end
  let(:validator) { Reports::PanelDefinitionValidator.new(definition: definition, account: account, user: admin) }

  before { account.enable_features!('contact_owner') }

  it 'groups owners when the feature is enabled' do
    create(:contact, account: account, assigned_agent: owner)
    expect(validator.validate).to be_empty
    result = described_class.new(definition: definition, panel: panel, account: account, user: admin).perform[:widgets].sole
    expect(result).to include(state: 'ready', value: 1)
    expect(result[:points].sole).to include(label: owner.name, value: 1)
  end

  %w[master_off lower_plan feature_off].each do |mode|
    it "refuses owner grouping after #{mode}, preserving the saved definition" do
      create(:contact, account: account, assigned_agent: owner)
      panel.assign_attributes(definition)
      panel.save!
      saved = panel.panel_definition.deep_dup
      case mode
      when 'master_off' then account.update!(settings: { contact_owner_enabled: false })
      when 'lower_plan' then plan.update!(feature_keys: [])
      when 'feature_off' then account.disable_features!('contact_owner')
      end
      account.reload

      expect(validator.validate).to include(path: 'widgets.0.block', code: 'unavailable_field')
      result = described_class.new(definition: saved, panel: panel, account: account, user: admin).perform[:widgets].sole
      expect(result).to include(state: 'error', error: 'invalid_configuration', value: nil, points: [])
      expect(result[:validation_errors]).to include(path: 'widgets.0.block', code: 'unavailable_field')
      expect(panel.reload.panel_definition).to eq(saved)
    end
  end

  it 'refuses contact-attribute owner grouping while keeping conversation attribution available' do
    attribute = create(:custom_attribute_definition, account: account, attribute_model: 'contact_attribute',
                                                     attribute_display_type: 'number', attribute_key: 'score')
    account.update!(settings: { contact_owner_enabled: false })
    block.merge!(data_source: 'attributes', calculation: nil, attribute_id: attribute.id.to_s, operation: 'sum')
    expect(validator.validate).to include(path: 'widgets.0.block', code: 'unavailable_field')

    attribute.update!(attribute_model: 'conversation_attribute')
    expect(validator.validate).to be_empty
    block.merge!(data_source: 'contacts', calculation: 'writing_contacts', attribute_id: nil, operation: nil)
    expect(validator.validate).to be_empty
    block.merge!(data_source: 'conversations', calculation: 'conversations_count')
    expect(validator.validate).to be_empty
  end

  it 'still runs conversation agent groups with owner priority off' do
    inbox = create(:inbox, account: account)
    create(:conversation, account: account, inbox: inbox, assignee: admin)
    account.update!(settings: { contact_owner_enabled: false })
    block.merge!(data_source: 'conversations', calculation: 'conversations_count')
    expect(validator.validate).to be_empty
    result = described_class.new(definition: definition, panel: panel, account: account, user: admin).perform[:widgets].sole
    expect(result[:points].sole).to include(label: admin.name, value: 1)
  end
end
