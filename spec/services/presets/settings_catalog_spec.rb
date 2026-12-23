require 'rails_helper'

RSpec.describe Presets::SettingsCatalog do
  %i[es en].each do |locale|
    it "provides complete, supported resources in #{locale}" do
      I18n.with_locale(locale) do
        described_class::AREAS.each do |area|
          items = described_class.items(area)
          expect(items.pluck(:id).uniq.size).to eq(items.size)
          expect(items.group_by { |item| item[:group] }.transform_values(&:size)).to eq(
            area == 'attributes' ? { 'store' => 8, 'appointments' => 7, 'food' => 8, 'services' => 7 } : described_class::GROUPS.index_with { 5 }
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
    %i[es en].each do |locale|
      %w[labels canned_responses].each do |area|
        names = I18n.with_locale(locale) do
          described_class.items(area).map { |item| item[:resources].last[:attributes].values_at(:title, :short_code).compact.first }
        end
        expect(names).to all(match(/\A[a-z0-9_-]+\z/))
        expect(names.uniq.size).to eq(names.size) if area == 'canned_responses'
      end
    end
  end
end
