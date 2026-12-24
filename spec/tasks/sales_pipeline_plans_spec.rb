require 'rails_helper'

RSpec.describe 'Sales pipeline plan tasks', type: :task do
  def run(name, **env)
    task = Rake::Task[name]
    task.all_prerequisite_tasks.each(&:reenable)
    task.reenable
    with_modified_env(env) { task.invoke }
  end

  it 'fills the feature matrix without giving Sales to any plan' do
    plans = %w[prueba gratis basico básico inicio crecimiento negocio escala developer].map do |slug|
      Plan.find_by(slug: slug) || Plan.create!(name: slug, slug: slug)
    end

    run('plans:fill_feature_keys', DRY_RUN: 'false')

    expect(plans.flat_map { |plan| plan.reload.feature_keys }).not_to include('sales_pipeline')
  end

  context 'when the owner already gave Sales to some plans by hand' do
    let!(:chosen) do
      %w[gratis inicio].map do |slug|
        Plan.create!(name: slug, slug: slug, price_monthly: slug == 'inicio' ? 79 : 0, feature_keys: %w[macros sales_pipeline])
      end
    end
    let!(:other) { Plan.create!(name: 'Basico', slug: 'basico', price_monthly: 19, feature_keys: %w[macros]) }

    it 'changes nothing when seeding or syncing' do
      account = create(:account, plan: chosen.last)

      run('plans:seed')
      run('plans:sync_features', DRY_RUN: 'false')

      expect(chosen.map { |plan| plan.reload.feature_keys }).to all(eq(%w[macros sales_pipeline]))
      expect(other.reload.feature_keys).to eq(%w[macros])
      expect(account.reload).to be_feature_enabled('sales_pipeline')
    end

    it 'keeps it there, and nowhere else, when plans are forced or refilled' do
      run('plans:seed', FORCE: '1')
      expect(chosen.first.reload.feature_keys).to eq(%w[shopify_integration sales_pipeline])
      expect(chosen.last.reload.feature_keys).to eq(%w[macros sales_pipeline customer_data_export])
      expect(other.reload.feature_keys).to eq(%w[macros customer_data_export])

      run('plans:fill_feature_keys', DRY_RUN: 'false')
      expect(chosen.map { |plan| plan.reload.feature_keys }).to all(include('sales_pipeline'))
      expect(other.reload.feature_keys).not_to include('sales_pipeline')
    end
  end
end
