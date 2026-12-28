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

  context 'when the account speaks Spanish' do
    before { account.update!(locale: 'es') }

    it 'creates valid Spanish label names and reply shortcuts, and uses that label in the macro' do
      service = described_class.new(account: account, user: user, area: 'macros')
      service.activate(%w[kitchen_check])
      expect(account.labels.pluck(:title)).to eq(['consultar-cocina'])
      expect(account.macros.sole.actions.first).to include('action_name' => 'add_label', 'action_params' => ['consultar-cocina'])
      described_class.new(account: account, user: user, area: 'canned_responses').activate(%w[order_status menu_request])
      expect(account.canned_responses.pluck(:short_code)).to contain_exactly('estado-pedido', 'pedir-menu')
    end

    it 'shows the name that will be created in the catalog' do
      items = described_class.new(account: account, user: user, area: 'labels').catalog.index_by { |item| item[:id] }
      expect(items.fetch('kitchen_check')[:display_name]).to eq('consultar-cocina')
      replies = described_class.new(account: account, user: user, area: 'canned_responses').catalog.index_by { |item| item[:id] }
      expect(replies.fetch('order_status')[:display_name]).to eq('/estado-pedido')
    end

    it 'recognises label and reply names created earlier in English and does not duplicate them' do
      account.labels.create!(title: 'kitchen-check', color: '#1f93ff')
      account.canned_responses.create!(short_code: 'order_status', content: 'Hola')
      labels = described_class.new(account: account, user: user, area: 'labels')
      replies = described_class.new(account: account, user: user, area: 'canned_responses')
      expect(labels.catalog.find { |item| item[:id] == 'kitchen_check' }[:installed]).to be(true)
      expect(replies.catalog.find { |item| item[:id] == 'order_status' }[:installed]).to be(true)
      expect { labels.activate(%w[kitchen_check]) }.not_to(change { account.labels.count })
      expect { replies.activate(%w[order_status]) }.not_to(change { account.canned_responses.count })
      expect(account.canned_responses.find_by(short_code: 'order_status').content).to eq('Hola')
    end

    it 'reuses an English label inside a macro instead of creating a Spanish twin' do
      account.labels.create!(title: 'kitchen-check', color: '#1f93ff')
      described_class.new(account: account, user: user, area: 'macros').activate(%w[kitchen_check])
      expect(account.labels.pluck(:title)).to eq(['kitchen-check'])
      expect(account.macros.sole.actions.first['action_params']).to eq(['kitchen-check'])
    end
  end

  it 'creates English names in an English account' do
    described_class.new(account: account, user: user, area: 'labels').activate(%w[kitchen_check])
    expect(account.labels.pluck(:title)).to eq(['kitchen-check'])
  end

  it 'activates both targets in the same label list and reuses their translated aliases' do
    account.update!(locale: 'es')
    existing = account.labels.create!(title: 'vip-customer', color: '#8e4ec6')
    service = described_class.new(account: account, user: user, area: 'labels')
    results = service.activate(%w[vip_customer price_inquiry])
    expect(results).to include(kind: 'labels', id: existing.id, created: false)
    expect(account.labels.pluck(:title)).to contain_exactly('vip-customer', 'consulta-precio')
    expect(service.activate(%w[vip_customer price_inquiry])).to all(include(created: false))
    expect(account.labels.count).to eq(2)
  end

  it 'gives rows different text and distinct label colours inside a business group' do
    %w[canned_responses macros labels].each do |area|
      items = described_class.new(account: account, user: user, area: area).catalog.select { |item| item[:group] == 'food' }
      expect(items.pluck(:description).uniq.size).to eq(items.size)
    end
    food = Presets::SettingsCatalog.items('labels').select { |item| item[:group] == 'food' }
    colours = food.map { |item| item[:resources].last[:attributes][:color] }
    expect(colours.uniq.size).to eq(colours.size)
  end
end
