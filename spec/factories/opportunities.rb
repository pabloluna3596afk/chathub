FactoryBot.define do
  factory :opportunity do
    account
    contact { association(:contact, account: account) }
    pipeline_stage { association(:pipeline_stage, account: account) }
    stage_entered_at { Time.current }
    status { pipeline_stage.kind }
    source { 'manual' }
  end
end
