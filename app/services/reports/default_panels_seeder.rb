# Seeds the three default saved report panels for a new account.
# Idempotent by panel name — safe if migration already created them.
class Reports::DefaultPanelsSeeder
  DEFAULT_PANELS = JSON.parse(Rails.root.join('app/javascript/shared/constants/defaultReportPanels.json').read).freeze
  DEFAULT_NAMES = DEFAULT_PANELS.pluck('name').freeze

  def initialize(account:)
    @account = account
  end

  def perform
    creator = @account.administrators.order(:id).first || @account.users.order(:id).first
    return if creator.blank?

    existing = @account.saved_report_panels.where(name: DEFAULT_NAMES).pluck(:name)
    default_panels.each do |attrs|
      next if existing.include?(attrs[:name])

      @account.saved_report_panels.create!(
        attrs.merge(created_by: creator, filters: [], business_hours: false)
      )
    end
  end

  private

  def default_panels
    DEFAULT_PANELS.deep_dup.map(&:symbolize_keys)
  end
end
