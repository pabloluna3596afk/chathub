require 'rails_helper'

RSpec.describe TextMatcher do
  let(:account) { create(:account) }

  def found(query)
    account.contacts.where(described_class.new(query).any_of('contacts.name')).pluck(:name)
  end

  it 'ignores accents and case in both directions' do
    create(:contact, account: account, name: 'José Muñoz')
    create(:contact, account: account, name: 'JOSE MUNOZ')
    create(:contact, account: account, name: 'ÁNGELA')
    create(:contact, account: account, name: 'Pedro')

    ['jose', 'JOSÉ', 'josé muñoz', 'Jose Munoz', "Jose\u0301"].each do |query|
      expect(found(query)).to contain_exactly('José Muñoz', 'JOSE MUNOZ'), query
    end
    expect(found('angela')).to eq(['ÁNGELA'])
  end

  it 'reads symbols literally' do
    create(:contact, account: account, name: '100% (a+b) [x] a_b')
    create(:contact, account: account, name: '1000 aab axb')

    ['100%', '(a+b)', '[x]', 'a_b', '% ('].each { |query| expect(found(query)).to eq(['100% (a+b) [x] a_b']), query }
    expect(found('\\')).to be_empty
    expect(found('.*')).to be_empty
  end

  it 'accepts null bytes and very long queries' do
    create(:contact, account: account, name: 'José')

    expect(found("jo\0se")).to eq(['José'])
    expect(found('ñ' * 20_000)).to be_empty
  end

  it 'reads the digits of a phone only when the query is one' do
    expect(described_class.new('+57 (300) 123-4567').phone_digits).to eq('573001234567')
    expect(described_class.new('0991 234 567').phone_digits).to eq('991234567')
    expect(described_class.new('+1').phone_digits).to be_nil
    expect(described_class.new('calle 123').phone_digits).to be_nil
  end
end
