require 'rails_helper'

# The owner decides by hand, in Super Admin, who has Sales.
RSpec.describe 'Sales pipeline access', type: :request do
  let(:super_admin) { create(:super_admin) }
  let(:plan) { Plan.create!(name: 'Chosen', slug: 'chosen', feature_keys: ['macros']) }
  let!(:account) { create(:account, plan: plan) }
  let(:admin) { create(:user, account: account, role: :administrator) }

  def edit_plan(keys)
    sign_in(super_admin, scope: :super_admin)
    perform_enqueued_jobs(only: Plans::SyncPlanAccountsJob) do
      patch "/super_admin/plans/#{plan.id}", params: { plan: { feature_keys: keys } }
    end
    expect(response).to have_http_status(:redirect)
    account.reload
  end

  def sales_status
    get "/api/v1/accounts/#{account.id}/opportunities", headers: admin.create_new_auth_token
    response.status
  end

  def dashboard_flag
    get "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token
    response.parsed_body.dig('features', 'sales_pipeline')
  end

  def expect_sales_hidden
    expect(account.reload).not_to be_feature_enabled('sales_pipeline')
    expect(sales_status).to eq(403)
    expect(dashboard_flag).to be_falsey
    expect { Opportunities::StaleAlertsJob.perform_now(account.id) }.not_to change(Notification, :count)
    expect { Opportunities::StaleAlertsSchedulerJob.perform_now }.not_to have_enqueued_job(Opportunities::StaleAlertsJob)
  end

  def expect_sales_visible
    expect(account.reload).to be_feature_enabled('sales_pipeline')
    expect(sales_status).to eq(200)
    expect(dashboard_flag).to be(true)
  end

  it 'is off by default, with and without a plan' do
    expect(create(:account)).not_to be_feature_enabled('sales_pipeline')
    expect_sales_hidden
  end

  it 'turns on for one account from its Super Admin form' do
    account.update!(plan: nil)
    sign_in(super_admin, scope: :super_admin)
    patch "/super_admin/accounts/#{account.id}", params: {
      account: { name: account.name }, enabled_features: { _present: '1', feature_sales_pipeline: 'true' }
    }

    expect_sales_visible
  end

  it 'turns on for one account whose plan does not include it, as an exception' do
    sign_in(super_admin, scope: :super_admin)
    post "/super_admin/accounts/#{account.id}/feature_override", params: {
      feature_key: 'sales_pipeline', enabled: 'true', reason: 'Trial', expires_at: 5.days.from_now.to_date.iso8601
    }

    expect_sales_visible
  end

  it 'offers Sales in the plan editor and reaches the accounts of that plan only' do
    other = create(:account, plan: Plan.create!(name: 'Other', slug: 'other', feature_keys: ['macros']))
    sign_in(super_admin, scope: :super_admin)
    get "/super_admin/plans/#{plan.id}/edit"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('plan_feature_sales_pipeline')

    edit_plan(%w[macros sales_pipeline])

    expect_sales_visible
    expect(other.reload).not_to be_feature_enabled('sales_pipeline')
  end

  it 'hides Sales when it leaves the plan or the account changes plan, and brings the same data back' do
    edit_plan(%w[macros sales_pipeline])
    stage = create(:pipeline_stage, account: account, stale_after_days: 3)
    stage.update_column(:stale_alerts_since, 1.month.ago) # rubocop:disable Rails/SkipsModelValidations
    sale = create(:opportunity, account: account, pipeline_stage: stage, assignee: admin, stage_entered_at: 3.days.ago - 1.hour)
    expect_sales_visible

    edit_plan(['macros'])
    expect_sales_hidden

    edit_plan(%w[macros sales_pipeline])
    expect_sales_visible

    account.update!(plan: Plan.create!(name: 'Without', slug: 'without', feature_keys: ['macros']))
    expect_sales_hidden

    account.update!(plan: plan.reload)
    expect_sales_visible
    expect(sale.reload).to have_attributes(status: 'open', pipeline_stage_id: stage.id)
    expect(sale).to be_stale
    expect { Opportunities::StaleAlertsJob.perform_now(account.id) }.not_to change(admin.notifications.where(account: account), :count)
  end
end
