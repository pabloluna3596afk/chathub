require 'rails_helper'

RSpec.describe DataExports::ContactSelection do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }

  it 'keeps document numbers and custom attributes in the default columns' do
    create(:custom_attribute_definition, account: account, attribute_model: 'contact_attribute', attribute_key: 'membership')
    selection = described_class.new(account: account, user: user, options: {}).validate!
    expect(selection.columns).to eq(%w[id name email document_number phone_number labels membership])
    expect(selection.format).to eq('csv')
  end

  it 'accepts XLSX, virtual fields and custom attributes without dropping column order' do
    account.update!(plan: Plan.create!(name: 'Negocio', slug: 'negocio', feature_keys: ['contact_owner']))
    account.enable_features!('contact_owner')
    create(:custom_attribute_definition, account: account, attribute_model: 'contact_attribute', attribute_key: 'membership')
    columns = %w[document_number assigned_agent company_name city country membership labels]
    selection = described_class.new(account: account, user: user, options: { column_names: columns, export_format: 'xlsx' }).validate!
    expect(selection.columns).to eq(columns)
    expect(selection.format).to eq('xlsx')
  end

  it 'rejects malformed options and unsupported columns before a job is created' do
    [
      { column_names: 'name' }, { column_names: [1] }, { column_names: ['unknown_column'] },
      { payload: 'filter' }, { payload: [{ attribute_key: 'name', filter_operator: 'contains', values: 'text' }] },
      { export_format: 'XLSX' }, { export_format: nil }, { unknown_option: true }
    ].each do |options|
      expect { described_class.new(account: account, user: user, options: options).validate! }.to raise_error(DataExports::InvalidOptions)
    end
  end

  it 'filters within the account and rejects another account’s label' do
    label = create(:label, account: account, title: 'selected')
    selected = create(:contact, :with_email, account: account)
    selected.add_labels(label.title)
    create(:contact, :with_email, account: account)
    other = create(:contact, :with_email)
    other.add_labels(label.title)
    selection = described_class.new(account: account, user: user, options: { label: label.title }).validate!
    expect(selection.contacts).to contain_exactly(selected)

    foreign = create(:label, title: 'foreign')
    expect do
      described_class.new(account: account, user: user, options: { label: foreign.title }).validate!
    end.to raise_error(DataExports::InvalidOptions)
  end

  it 'rejects a custom attribute colliding with a standard field' do
    create(:custom_attribute_definition, account: account, attribute_model: 'contact_attribute', attribute_key: 'document_number')
    expect do
      described_class.new(account: account, user: user, options: { column_names: ['document_number'] }).validate!
    end.to raise_error(DataExports::InvalidOptions)
  end

  it 'enforces the owner feature for both requested columns and saved filters' do
    account.update!(settings: { contact_owner_enabled: false })
    [{ column_names: ['assigned_agent'] },
     { payload: [{ attribute_key: 'assigned_agent_id', filter_operator: 'equal_to', values: [user.id] }] }].each do |options|
      expect { described_class.new(account: account, user: user, options: options).validate! }.to raise_error(CustomExceptions::ContactOwner)
    end
  end
end
