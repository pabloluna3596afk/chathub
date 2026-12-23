FactoryBot.define do
  factory :pipeline_stage do
    account
    sequence(:name) { |n| "Stage #{n}" }
    kind { 'open' }
    position { 0 }
    color { 'slate' }

    trait :new do
      name { 'New' }
      system_key { 'new' }
    end

    trait :won do
      name { 'Won' }
      system_key { 'won' }
      kind { 'won' }
    end

    trait :lost do
      name { 'Lost' }
      system_key { 'lost' }
      kind { 'lost' }
    end
  end
end
