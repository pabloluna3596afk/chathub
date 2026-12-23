class SavedReportPanel < ApplicationRecord
  DATE_PRESETS = %w[today yesterday this_week last_7_days last_30_days this_month last_month custom].freeze
  MAX_WIDGETS = 1000
  MAX_FILTERS = 10
  MAX_PER_ACCOUNT = Limits::MAX_SAVED_REPORT_PANELS_PER_ACCOUNT
  CONTACT_FILTER_TYPES = %w[contact contact_attribute].freeze

  belongs_to :account
  # The author may be deleted later, and the panel has to stay editable.
  belongs_to :created_by, class_name: 'User', optional: true

  before_save :wrap_widgets

  attr_writer :calculations, :sharing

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
    @sharing = sharing
    super
  end

  validates :created_by, presence: true, on: :create
  validates :schema_version, inclusion: { in: [2] }
  validate :validate_definition
  validate :validate_account_limit, on: :create

  scope :ordered, -> { order(favorite: :desc, updated_at: :desc) }

  def widgets
    raw = self[:widgets]
    return raw unless raw.is_a?(Hash) && raw['__panel_schema'] == 2
    return raw.fetch('items') unless raw.key?('sheets')

    flatten_legacy_sheets(raw)
  end

  def panel_definition
    attributes.slice(*Reports::PanelDefinitionValidator::KEYS).merge('widgets' => widgets, 'calculations' => calculations,
                                                                     'sharing' => sharing)
  end

  private

  def flatten_legacy_sheets(raw)
    order = raw.fetch('sheets').each_with_index.to_h { |sheet, index| [sheet.fetch('id'), index] }
    sorted = raw.fetch('items').each_with_index.sort_by do |widget, index|
      [order.fetch(widget.fetch('sheet_id', 'main')), index]
    end
    sorted.map do |widget, _index|
      flat = widget.except('sheet_id').deep_dup
      minimum_width, minimum_height = Reports::PanelLayoutValidator::MINIMUM_LAYOUT.fetch(flat.fetch('block').fetch('kind'))
      layout = flat.fetch('layout', {})
      flat['layout'] = { 'width' => [layout.fetch('width', minimum_width), minimum_width].max,
                         'height' => [layout.fetch('height', minimum_height), minimum_height].max }
      flat
    end
  end

  def wrap_widgets
    self[:widgets] = { '__panel_schema' => 2, 'items' => widgets, 'calculations' => calculations, 'sharing' => sharing }
  end

  def validate_definition
    saved = attribute_in_database('widgets')
    Reports::PanelDefinitionValidator.new(definition: panel_definition, account: account, user: nil,
                                          saved_sharing: (saved.is_a?(Hash) && saved['sharing']) || {}).validate.each do |error|
      errors.add(:base, "#{error[:path]}: #{error[:code]}")
    end
  end

  def validate_account_limit
    return if account.saved_report_panels.count < MAX_PER_ACCOUNT

    errors.add(:base, 'panel limit reached for this account')
  end
end
