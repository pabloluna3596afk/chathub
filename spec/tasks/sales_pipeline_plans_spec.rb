require 'rails_helper'

RSpec.describe 'Sales pipeline plan tasks', type: :task do
  let!(:plan) { Plan.create!(name: 'Free pipeline', slug: 'gratis', feature_keys: ['captain_integration'], captain_copilot_responses: 0) }

  it 'defaults to a dry run, applies idempotently and enables manual access without AI quota' do
    task = Rake::Task['plans:add_sales_pipeline_feature_key']
    with_modified_env DRY_RUN: nil do
      task.execute
      expect(plan.reload.feature_keys).to eq(['captain_integration'])
    end
    with_modified_env DRY_RUN: 'false' do
      2.times { task.execute }
    end
    expect(plan.reload.feature_keys).to eq(%w[captain_integration sales_pipeline])
    account = create(:account, plan: plan)
    expect(account).to be_feature_enabled('sales_pipeline')
    expect(account.pipeline_stages).to be_empty
    expect(plan.captain_copilot_responses).to eq(0)
  end

  it 'keeps the feature in every known tier when replacing the feature matrix' do
    plans = %w[prueba gratis basico básico inicio crecimiento negocio escala developer].map do |slug|
      Plan.find_by(slug: slug) || Plan.create!(name: slug, slug: slug)
    end
    with_modified_env DRY_RUN: 'false' do
      Rake::Task['plans:fill_feature_keys'].execute
    end
    expect(plans.map { |tier| tier.reload.feature_keys }).to all(include('sales_pipeline'))
  end

  it 'seeds new catalog plans with sales pipeline' do
    Rake::Task['plans:seed'].execute
    expect(Plan.where.not(slug: 'gratis').pluck(:feature_keys)).to all(include('sales_pipeline'))
  end

  it 'respects plan removal and account overrides without deleting catalog data' do
    plan.update!(feature_keys: %w[captain_integration sales_pipeline])
    account = create(:account, plan: plan)
    stage = account.pipeline_stages.create!(name: 'Custom')
    plan.update!(feature_keys: ['captain_integration'])
    Plans::AccountFeatureSync.call(account)
    expect(account.reload).not_to be_feature_enabled('sales_pipeline')
    expect(stage.reload.name).to eq('Custom')

    AccountFeatureOverride.create!(
      account: account,
      created_by: create(:user),
      feature_key: 'sales_pipeline',
      enabled: true,
      reason: 'Owner exception',
      expires_at: 1.day.from_now
    )
    Plans::AccountFeatureSync.call(account)
    expect(account.reload).to be_feature_enabled('sales_pipeline')
    expect(Featurable::FEATURES_BY_COLUMN.fetch('feature_flags_ext_1').values).to include(:feature_sales_pipeline)
  end
end
