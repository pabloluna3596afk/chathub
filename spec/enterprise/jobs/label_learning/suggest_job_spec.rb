require 'rails_helper'

RSpec.describe LabelLearning::SuggestJob do
  it 'does no work if the conversation has been deleted' do
    expect(LabelLearning::Suggester).not_to receive(:new)

    described_class.perform_now(-1)
  end

  it 'deletes the suggestion with the conversation' do
    chat = create(:conversation)
    row = LabelLearning::Suggestion.create!(account: chat.account, conversation: chat, calculated_at: Time.current)

    chat.destroy!

    expect(LabelLearning::Suggestion.exists?(row.id)).to be(false)
    expect { described_class.perform_now(chat.id) }.not_to raise_error
  end
end
