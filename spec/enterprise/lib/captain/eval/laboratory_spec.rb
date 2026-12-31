require 'rails_helper'
require_relative '../../../../captain_eval/support'

RSpec.describe Captain::Eval::Laboratory do
  after { CaptainEval::Simulation.active = nil }

  let(:laboratory) { described_class.new }
  let(:suite) { Captain::Eval::Suite.new }

  before do
    CaptainEval::Support.simulated_runner
    suite.verticals.each { |vertical| laboratory.business_for(vertical) }
  end

  it 'creates the four fictitious businesses, each with its own account, WhatsApp inbox and connected assistant' do
    businesses = laboratory.businesses.values
    expect(laboratory.businesses.keys).to match_array(%w[citas nuevo servicios tienda])
    expect(businesses.map(&:account).uniq.size).to eq(4)
    businesses.each do |business|
      expect(business.inbox.channel).to be_a(Channel::Whatsapp)
      expect(business.inbox.captain_assistant).to eq(business.assistant)
      expect(business.account.name).to start_with('Laboratorio Captain')
    end
  end

  it 'uses only invented phone numbers and no real credentials' do
    channels = laboratory.businesses.values.map { |business| business.inbox.channel }
    expect(channels.map(&:phone_number)).to all(start_with('+59399000000'))
    expect(channels.map { |channel| channel.provider_config['api_key'] }.uniq).to eq(['laboratorio-sin-valor'])
  end

  it 'keeps the new business unconfigured, with no knowledge, and the others with their own knowledge' do
    expect(Captain::AssistantResponse.where(assistant_id: laboratory.businesses['nuevo'].assistant.id)).to be_empty
    expect(Captain::AssistantResponse.where(assistant_id: laboratory.businesses['citas'].assistant.id).count).to eq(
      suite.verticals.find { |vertical| vertical['vertical'] == 'citas' }.fetch('knowledge').size
    )
    expect(laboratory.businesses['citas'].assistant.account_id).not_to eq(laboratory.businesses['tienda'].assistant.account_id)
  end

  it 'applies a case setup and removes it afterwards' do
    business = laboratory.businesses['citas']
    guidelines = business.assistant.response_guidelines.dup
    count = Captain::AssistantResponse.where(assistant_id: business.assistant.id).count
    setup = { 'extra_guidelines' => ['Regla extra'], 'extra_knowledge' => [{ 'question' => '¿Algo extra?', 'answer' => 'Sí.' }] }
    laboratory.with_setup(business, setup) do
      expect(business.assistant.reload.response_guidelines).to include('Regla extra')
      expect(Captain::AssistantResponse.where(assistant_id: business.assistant.id).count).to eq(count + 1)
    end
    expect(business.assistant.reload.response_guidelines).to eq(guidelines)
    expect(Captain::AssistantResponse.where(assistant_id: business.assistant.id).count).to eq(count)
  end
end
