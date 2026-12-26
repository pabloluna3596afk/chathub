require 'rails_helper'

RSpec.describe Account, type: :model do
  let(:plan) { Plan.create!(name: 'Email plan', slug: 'email-plan', max_emails_per_day: 0) }
  let(:account) { create(:account, plan: plan) }

  describe 'plan email allowance' do
    it 'keeps a zero plan allowance instead of falling back to the installation limit' do
      InstallationConfig.find_or_initialize_by(name: 'ACCOUNT_EMAILS_LIMIT').update!(value: 200)

      expect(account.email_rate_limit).to eq(0)
    end

    it 'rejects an email reservation when the plan includes no emails' do
      expect(account.reserve_email_send_capacity).to be(false)
      expect(account.emails_sent_today).to eq(0)
    end

    it 'reports no sending capacity when the plan includes no emails' do
      expect(account).not_to be_within_email_rate_limit
    end

    it 'keeps the account override above a zero plan allowance' do
      account.update!(limits: { 'emails' => 2 })

      expect(account.reserve_email_send_capacity(2)).to be(true)
      expect(account.reserve_email_send_capacity).to be(false)
      expect(account.emails_sent_today).to eq(2)
    end

    it 'reserves a positive plan allowance and stops at its limit' do
      plan.update!(max_emails_per_day: 2)

      expect(account.reserve_email_send_capacity(2)).to be(true)
      expect(account.reserve_email_send_capacity).to be(false)
      expect(account.emails_sent_today).to eq(2)
    end

    it 'preserves an explicitly unlimited plan allowance' do
      plan.update!(limits: { 'max_emails_per_day' => nil })

      expect(account.email_rate_limit).to eq(ChatwootApp.max_limit)
    end
  end
end
