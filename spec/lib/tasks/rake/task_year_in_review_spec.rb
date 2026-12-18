require 'rails_helper'
require 'rake'

RSpec.describe Rake::Task do
  let(:account) { create(:account) }
  let!(:user) { create(:user, account: account, ui_settings: { 'locale' => 'es', 'theme' => 'dark' }) }
  let(:other_account) { create(:account) }
  let!(:other_user) { create(:user, account: other_account) }

  around do |example|
    original_application = Rake.application
    Rake.application = Rake::Application.new
    described_class.define_task(:environment)
    load Rails.root.join('enterprise/lib/tasks/year_in_review.rake')
    example.run
  ensure
    Rake.application = original_application
  end

  it 'builds the chosen account without changing other accounts or existing preferences' do
    described_class['year_in_review:build'].invoke('2026', account.id.to_s)

    expect(user.reload.ui_settings).to include('locale' => 'es', 'theme' => 'dark')
    expect(user.ui_settings["year_in_review_#{account.id}_2026"]).to include('year' => 2026, 'total_conversations' => 0)
    expect(other_user.reload.ui_settings).not_to have_key("year_in_review_#{other_account.id}_2026")
  end
end
