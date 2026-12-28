require 'rails_helper'

RSpec.describe Presets::SettingsCatalog do
  %i[es en].each do |locale|
    it "provides complete, supported resources in #{locale}" do
      I18n.with_locale(locale) do
        described_class::AREAS.each do |area|
          items = described_class.items(area)
          expect(items.pluck(:id).uniq.size).to eq(items.size)
          expect(items.group_by { |item| item[:group] }.transform_values(&:size)).to eq(
            case area
            when 'attributes' then { 'store' => 8, 'appointments' => 7, 'food' => 8, 'services' => 7 }
            when 'labels' then { 'general' => 10, 'store' => 6, 'appointments' => 6, 'food' => 6, 'services' => 6 }
            else described_class::GROUPS.index_with { 5 }
            end
          )
          items.each do |item|
            expect(item.values_at(:title, :description)).to all(be_present)
            item[:resources].each do |resource|
              attributes = resource[:attributes]
              if resource[:kind] == 'attributes'
                expect(CustomAttributeDefinition.attribute_display_types).to have_key(attributes[:attribute_display_type])
                expect(attributes[:attribute_values]).to be_present if attributes[:attribute_display_type] == 'list'
              elsif resource[:kind] == 'macros'
                expect(attributes[:actions].pluck(:action_name)).to eq(['add_private_note'])
              end
            end
          end
        end
      end
    end
  end

  it 'groups ten contact and twenty-four conversation presets without persisting their target' do
    items = described_class.items('labels')
    expect(items.group_by { |item| item[:target] }.transform_values(&:size)).to eq('contact' => 10, 'conversation' => 24)
    items.flat_map { |item| item[:resources] }.each do |resource|
      expect(resource[:attributes]).not_to have_key(:target)
    end
    (described_class::AREAS - ['labels']).each do |area|
      described_class.items(area).each { |item| expect(item).not_to have_key(:target) }
    end
  end

  it 'preserves every historical label colour, including labels reused by macros' do
    historical = described_class::LABELS.values.flatten.map { |id| id == 'food_payment_pending' ? 'payment_pending' : id }.uniq
    historical.each_with_index do |id, index|
      expect(described_class.label(id)[:attributes][:color]).to eq(described_class::LABEL_COLORS[index % 12])
    end
    described_class.items('macros').each do |item|
      label = item[:resources].first
      expect(label).to eq(described_class.label(label[:key]))
    end
  end

  it 'uses one resource identity for fields shared by food and store' do
    items = described_class.items('attributes').index_by { |item| item[:id] }
    %w[order_number delivery_address payment_method].each do |key|
      food = items.fetch("food_#{key}")[:resources].sole
      store = items.fetch(key)[:resources].sole
      expect(food.values_at(:key, :attributes)).to eq(store.values_at(:key, :attributes))
    end
  end

  it 'uses only the requested contact fields and checkbox type' do
    resources = described_class.items('attributes').flat_map { |item| item[:resources] }
    contacts = resources.select { |resource| resource[:attributes][:attribute_model] == 'contact_attribute' }
    expect(contacts.pluck(:key)).to contain_exactly('dietary_notes', 'preferred_professional')
    expect(resources.find { |resource| resource[:key] == 'first_visit' }[:attributes][:attribute_display_type]).to eq('checkbox')
  end

  it 'offers the agreed Spanish list options without requesting payment details' do
    I18n.with_locale(:es) do
      resources = described_class.items('attributes').flat_map { |item| item[:resources] }.index_by { |resource| resource[:key] }
      expect(resources.fetch('payment_method')[:attributes][:attribute_values]).to eq(%w[Efectivo Transferencia Tarjeta])
      expect(resources.fetch('order_type')[:attributes][:attribute_values]).to eq(['En el local', 'Para llevar', 'A domicilio'])
      expect(resources.fetch('return_reason')[:attributes][:attribute_values]).to eq(['Talla', 'Producto dañado', 'Producto equivocado', 'Otro'])
      expect(resources.fetch('preferred_time')[:attributes][:attribute_values]).to eq(%w[Mañana Tarde Noche])
      expect(resources.fetch('service_urgency')[:attributes][:attribute_values]).to eq(['Normal', 'Esta semana', 'Hoy'])
    end
  end

  it 'ships valid, unique label names and reply shortcuts in every language' do
    %i[es en].product(%w[labels canned_responses]).each do |locale, area|
      names = I18n.with_locale(locale) do
        described_class.items(area).map { |item| item[:resources].last[:attributes].values_at(:title, :short_code).compact.first }
      end
      expect(names).to all(match(/\A[a-z0-9_-]+\z/))
      expect(names.uniq.size).to eq(names.size) if area == 'canned_responses'
    end
  end
end
