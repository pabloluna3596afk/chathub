require 'rails_helper'
require Rails.root.join('db/migrate/20261225120000_add_own_ai_key_to_developer_plan')

RSpec.describe AddOwnAiKeyToDeveloperPlan, type: :model do
  let(:migration) { described_class.new }
  let!(:developer) { Plan.create!(name: 'Developer', slug: 'developer', is_active: false, is_public: false, feature_keys: ['captain_integration']) }
  let!(:paid) { Plan.create!(name: 'Paid', slug: 'paid', price_monthly: 19, feature_keys: ['automations']) }

  it 'adds the own AI key only to Developer, is idempotent and reversible' do
    2.times { migration.migrate(:up) }
    expect(developer.reload.feature_keys).to eq(%w[captain_integration own_ai_key])
    expect(paid.reload.feature_keys).to eq(['automations'])
    expect(developer.reload).to have_attributes(is_active: false, is_public: false)

    2.times { migration.migrate(:down) }
    expect(developer.reload.feature_keys).to eq(['captain_integration'])
  end
end
