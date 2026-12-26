require 'rails_helper'

RSpec.describe Contacts::BulkSelectionResolver do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let!(:jose_us) { create(:contact, account: account, name: 'José', email: 'a@us.com', additional_attributes: { country_code: 'US' }) }
  let!(:jose_co) { create(:contact, account: account, name: 'Jose', email: 'a@co.com', additional_attributes: { country_code: 'CO' }) }
  let!(:ana_us) { create(:contact, account: account, name: 'Ana', email: 'ana@us.com', additional_attributes: { country_code: 'US' }) }
  let!(:jose_visitor) { create(:contact, account: account, name: 'José visitante') }
  let(:payload) { [{ attribute_key: 'country_code', filter_operator: 'equal_to', values: ['US'], query_operator: nil }] }

  def ids(params)
    described_class.new(account: account, user: user, params: params.merge(select_all: true)).contact_ids
  end

  it 'selects the same contacts the list shows for each combination' do
    jose_co.update_labels(['vip'])
    ana_us.update_labels(['vip'])

    expect(ids(search: 'jose')).to contain_exactly(jose_us.id, jose_co.id, jose_visitor.id)
    expect(ids(payload: payload)).to contain_exactly(jose_us.id, ana_us.id)
    expect(ids(payload: payload, search: 'jose')).to eq([jose_us.id])
    expect(ids(label: 'vip', search: 'jose')).to eq([jose_co.id])
  end
end
