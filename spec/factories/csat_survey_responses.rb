# frozen_string_literal: true

FactoryBot.define do
  factory :csat_survey_response do
    rating { 1 }
    feedback_message { Faker::Movie.quote }
    account { create(:account) }
    contact { association :contact, account: account }
    conversation { association :conversation, account: account, contact: contact }
    message { association :message, account: account, conversation: conversation, inbox: conversation.inbox }
  end
end
