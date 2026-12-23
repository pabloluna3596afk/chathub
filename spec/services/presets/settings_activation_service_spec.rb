require 'rails_helper'

RSpec.describe Presets::SettingsActivationService do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }

  before do
    account.enable_features!('custom_attributes', 'labels', 'macros', 'canned_responses')
  end

  %w[attributes labels macros canned_responses].each do |area|
    it "activates every food #{area} preset and safely repeats the batch" do
      service = described_class.new(account: account, user: user, area: area)
      ids = service.catalog.select { |item| item[:group] == 'food' }.pluck(:id)
      results = service.activate(ids)
      expect(results.count { |result| result[:created] }).to eq(area == 'macros' ? 10 : ids.size)
      expect(service.activate(ids)).to all(include(created: false))
      expect(service.catalog.select { |item| item[:group] == 'food' }).to all(include(installed: true))
      expect(account.macros.flat_map(&:actions).pluck('action_name').uniq).to contain_exactly('add_label', 'add_private_note') if area == 'macros'
    end
  end

  it 'marks shared fields as installed in another group without duplicating them' do
    service = described_class.new(account: account, user: user, area: 'attributes')
    service.activate(%w[food_order_number food_payment_method food_delivery_address])
    shared_keys = %w[order_number payment_method delivery_address]
    expect(service.catalog.select { |item| shared_keys.include?(item[:id]) }).to all(include(installed: true))
    expect { service.activate(%w[order_number payment_method delivery_address]) }.not_to(change { account.custom_attribute_definitions.count })
  end

  it 'keeps all twenty macros distinct while sharing the pending payment label' do
    service = described_class.new(account: account, user: user, area: 'macros')
    service.activate(service.catalog.pluck(:id))
    expect(account.macros.count).to eq(20)
    expect(account.labels.count).to eq(19)
  end

  it 'reuses a previously installed food order attribute even after its key was edited' do
    old = account.custom_attribute_definitions.create!(attribute_key: 'edited_order', attribute_display_name: 'Mi pedido',
                                                       attribute_display_type: 'text', attribute_model: 'conversation_attribute')
    account.update!(settings: { 'settings_presets' => { 'attributes:food_order_number' => old.id } })
    service = described_class.new(account: account, user: user, area: 'attributes')
    expect(service.activate(%w[order_number food_order_number])).to eq([{ kind: 'attributes', id: old.id, created: false }])
    expect(old.reload.attribute_key).to eq('edited_order')
  end

  it 'does not overwrite a customer attribute using the same key with another type' do
    existing = account.custom_attribute_definitions.create!(attribute_key: 'payment_method', attribute_display_name: 'Pago propio',
                                                            attribute_display_type: 'number', attribute_model: 'conversation_attribute')
    service = described_class.new(account: account, user: user, area: 'attributes')
    expect(service.activate(%w[payment_method food_payment_method])).to eq([{ kind: 'attributes', id: existing.id, created: false }])
    expect(existing.reload).to have_attributes(attribute_display_type: 'number', attribute_display_name: 'Pago propio')
  end

  it 'reuses the old food order key without migrating or renaming it' do
    existing = account.custom_attribute_definitions.create!(attribute_key: 'food_order_number', attribute_display_name: 'Pedido comida',
                                                            attribute_display_type: 'text', attribute_model: 'conversation_attribute')
    service = described_class.new(account: account, user: user, area: 'attributes')
    expect(service.activate(['order_number']).sole).to include(id: existing.id, created: false)
    expect(existing.reload.attribute_key).to eq('food_order_number')
  end

  it 'rejects the entire batch before creating labels when it exceeds the macro limit' do
    allow(account).to receive(:plan_limit).with(:max_macros).and_return(4)
    service = described_class.new(account: account, user: user, area: 'macros')
    ids = service.catalog.select { |item| item[:group] == 'food' }.pluck(:id)
    expect { service.activate(ids) }.to raise_error(described_class::Unavailable)
    expect(account.macros.count).to eq(0)
    expect(account.labels.count).to eq(0)
  end

  it 'allows a full replay at the macro limit and shares the pending payment label' do
    allow(account).to receive(:plan_limit).with(:max_macros).and_return(5)
    service = described_class.new(account: account, user: user, area: 'macros')
    ids = service.catalog.select { |item| item[:group] == 'food' }.pluck(:id)
    service.activate(ids)
    expect(service.activate(ids)).to all(include(created: false))
    expect(account.macros.count).to eq(5)
    labels = described_class.new(account: account, user: user, area: 'labels')
    expect(labels.catalog.find { |item| item[:id] == 'payment_pending' }).to include(installed: true)
  end
end
