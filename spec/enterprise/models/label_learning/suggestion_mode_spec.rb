require 'rails_helper'

RSpec.describe LabelLearning::SuggestionMode do
  let(:account) { learning_account }

  before { allow(Llm::Config).to receive(:api_key_configured?).and_return(true) }

  it 'is off by default, for new accounts and for those that never touched it' do
    expect(account.settings).not_to include('label_suggestion_mode')
    expect(account.label_suggestion_mode).to eq('off')
    expect(account.label_suggestions_on?).to be(false)
    expect(account.settings_for_api).to include('label_suggestion_mode' => 'off')
  end

  it 'accepts only the three values' do
    %w[off ready all].each do |mode|
      account.update!(label_suggestion_mode: mode)
      expect(Account.find(account.id).label_suggestion_mode).to eq(mode)
    end
    account.label_suggestion_mode = 'always'

    expect(account).not_to be_valid
  end

  it 'reads an unknown stored value as off' do
    account.settings = account.settings.merge('label_suggestion_mode' => 'weird')

    expect(account.label_suggestion_mode).to eq('off')
  end

  it 'cannot be turned on by an account that cannot learn, but can always be turned off' do
    account.disable_features!('captain_integration')
    account.label_suggestion_mode = 'all'
    expect(account).not_to be_valid

    account.label_suggestion_mode = 'off'
    expect(account).to be_valid
  end
end
