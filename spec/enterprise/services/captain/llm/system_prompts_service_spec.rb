require 'rails_helper'

RSpec.describe Captain::Llm::SystemPromptsService do
  ['.', '🌸', "\u00a0"].each do |name|
    it "omits unusable name #{name.inspect} without losing identifying fields" do
      prompt = described_class.assistant_response_generator('Support', 'Product', {}, contact: { name: name, email: 'ana@example.test' })
      expect(prompt).not_to include('- Name:')
      expect(prompt).to include('- Email: ana@example.test')
    end
  end

  it 'keeps a meaningful Unicode contact name' do
    prompt = described_class.assistant_response_generator('Support', 'Product', {}, contact: { name: 'Ana 🌸' })
    expect(prompt).to include('- Name: Ana 🌸')
  end
end
