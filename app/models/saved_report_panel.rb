class SavedReportPanel < ApplicationRecord
  DATE_PRESETS = %w[today yesterday this_week last_7_days last_30_days this_month last_month custom].freeze
  MAX_WIDGETS = 1000
  MAX_FILTERS = 10
  MAX_PER_ACCOUNT = Limits::MAX_SAVED_REPORT_PANELS_PER_ACCOUNT
  CONTACT_FILTER_TYPES = %w[contact contact_attribute].freeze

  belongs_to :account
  belongs_to :created_by, class_name: 'User'

  before_save :wrap_widgets

  attr_writer :calculations, :sheets, :sharing

  def sheets
    return @sheets unless @sheets.nil?

    self[:widgets].is_a?(Hash) ? self[:widgets].fetch('sheets', default_sheets) : default_sheets
  end

  def sharing
    return @sharing unless @sharing.nil?

    self[:widgets].is_a?(Hash) ? self[:widgets].fetch('sharing', { 'mode' => 'admins' }) : { 'mode' => 'admins' }
  end

  def calculations
    return @calculations unless @calculations.nil?

    self[:widgets].is_a?(Hash) ? self[:widgets].fetch('calculations', []) : []
  end

  def widgets=(value)
    @calculations = calculations
    @sheets = sheets
    @sharing = sharing
    super
  end

  validates :schema_version, inclusion: { in: [2] }
  validate :validate_definition
  validate :validate_account_limit, on: :create

  scope :ordered, -> { order(favorite: :desc, updated_at: :desc) }

  def widgets
    raw = self[:widgets]
    raw.is_a?(Hash) && raw['__panel_schema'] == 2 ? raw.fetch('items') : raw
  end

  def panel_definition
    attributes.slice(*Reports::PanelDefinitionValidator::KEYS).merge('widgets' => widgets, 'calculations' => calculations,
                                                                     'sheets' => sheets, 'sharing' => sharing)
  end

  private

  def default_sheets
    [{ 'id' => 'main', 'name' => 'Overview' }]
  end

  def wrap_widgets
    self[:widgets] = { '__panel_schema' => 2, 'items' => widgets, 'calculations' => calculations, 'sheets' => sheets, 'sharing' => sharing }
  end

  def validate_definition
    Reports::PanelDefinitionValidator.new(definition: panel_definition, account: account, user: created_by).validate.each do |error|
      errors.add(:base, "#{error[:path]}: #{error[:code]}")
    end
  end

  def validate_account_limit
    return if account.saved_report_panels.count < MAX_PER_ACCOUNT

    errors.add(:base, 'panel limit reached for this account')
  end
end
