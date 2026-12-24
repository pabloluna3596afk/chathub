json.partial! 'api/v1/models/account', formats: [:json], resource: @account
json.plan_id @account.plan_id
if @account.plan
  json.plan_summary do
    json.name @account.plan.name
    json.free @account.plan.price_monthly.to_d.zero? || @account.plan.is_default_trial?
  end
end
json.latest_chatwoot_version @latest_chatwoot_version
json.partial! 'enterprise/api/v1/accounts/partials/account', account: @account if ChatwootApp.enterprise?
