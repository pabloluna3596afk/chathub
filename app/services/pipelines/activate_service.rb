class Pipelines::ActivateService
  STAGES = {
    'es' => [['Nuevo', 'new', 'slate', 'open'], ['En conversación', 'in_conversation', 'blue', 'open'],
             ['Interesado', nil, 'iris', 'open'], ['Cotización', nil, 'amber', 'open'],
             ['Ganado', 'won', 'teal', 'won'], ['Perdido', 'lost', 'ruby', 'lost']],
    'en' => [['New', 'new', 'slate', 'open'], ['In conversation', 'in_conversation', 'blue', 'open'],
             ['Interested', nil, 'iris', 'open'], ['Quote', nil, 'amber', 'open'],
             ['Won', 'won', 'teal', 'won'], ['Lost', 'lost', 'ruby', 'lost']]
  }.freeze
  REASONS = { 'es' => ['Precio', 'No respondió', 'Compró en otro lado', 'No era lo que buscaba', 'Sin stock', 'Otro'],
              'en' => ['Price', 'No reply', 'Bought elsewhere', 'Not what they wanted', 'Out of stock', 'Other'] }.freeze
  EXPECTED_KINDS = { 'new' => 'open', 'in_conversation' => 'open', 'won' => 'won', 'lost' => 'lost' }.freeze
  STALE_DAYS = { 2 => 5, 3 => 3 }.freeze

  def initialize(account:, auto_create_inbox_ids: nil)
    @account = account
    @auto_create_inbox_ids = auto_create_inbox_ids
  end

  def perform
    account.with_lock do
      first_activation = account.pipeline_stages.empty?
      locale = account.locale.to_s.start_with?('es') ? 'es' : 'en'
      create_or_complete_stages(locale)
      create_initial_lost_reasons(locale) if first_activation
      configure_auto_creation(first_activation)
      account.pipeline_reentry_days ||= 7
      validate_complete_pipeline!
      account.save!
    end
    SalesPipelineSerializer.new(account).as_json(activated: true, opportunities: account.opportunities)
  end

  private

  attr_reader :account, :auto_create_inbox_ids

  def configure_auto_creation(first_activation)
    if first_activation
      account.pipeline_auto_create_inbox_ids = auto_create_inbox_ids || []
    else
      Pipelines::PruneInboxesService.new(account: account).perform
    end
  end

  def create_or_complete_stages(locale)
    return create_initial_stages(locale) if account.pipeline_stages.empty?

    add_missing_system_stages(locale)
  end

  def create_initial_stages(locale)
    STAGES.fetch(locale).each_with_index do |(name, key, color, kind), position|
      account.pipeline_stages.create!(name: name, system_key: key, kind: kind, color: color,
                                      position: position, stale_after_days: STALE_DAYS[position])
    end
  end

  def add_missing_system_stages(locale)
    STAGES.fetch(locale).each do |name, key, color, kind|
      next unless key && !account.pipeline_stages.exists?(system_key: key)

      existing = system_stage_candidate(name, kind)
      if existing
        existing.update!(system_key: key)
      else
        raise ActiveRecord::RecordInvalid, account if account.pipeline_stages.exists?(['LOWER(name) = LOWER(?)', name])

        position = account.pipeline_stages.where(kind: 'open').maximum(:position).to_i + 1
        account.pipeline_stages.create!(name: name, system_key: key, kind: kind, color: color, position: position)
      end
    end
  end

  def system_stage_candidate(name, kind)
    return account.pipeline_stages.find_by(kind: kind) if %w[won lost].include?(kind)

    account.pipeline_stages.find_by('LOWER(name) = LOWER(?) AND kind = ?', name, 'open')
  end

  def create_initial_lost_reasons(locale)
    REASONS.fetch(locale).each_with_index do |name, position|
      account.opportunity_lost_reasons.create!(name: name, position: position)
    end
  end

  def validate_complete_pipeline!
    valid = valid_system_stages? && valid_terminal_stages? && valid_inbox_settings? && valid_appointment_stage? && valid_reentry_days?
    raise ActiveRecord::RecordInvalid, account unless valid
  end

  def valid_system_stages?
    EXPECTED_KINDS.all? { |key, kind| account.pipeline_stages.exists?(system_key: key, kind: kind) }
  end

  def valid_terminal_stages?
    account.pipeline_stages.where(kind: 'won').count == 1 && account.pipeline_stages.where(kind: 'lost').count == 1
  end

  def valid_inbox_settings?
    ids = account.pipeline_auto_create_inbox_ids || []
    ids.is_a?(Array) && ids.all? { |id| id.is_a?(Integer) && id.positive? } && ids.uniq.size == ids.size &&
      Inbox.where(account_id: account.id, id: ids).count == ids.size
  end

  def valid_appointment_stage?
    id = account.pipeline_appointment_stage_id
    id.nil? || (id.is_a?(Integer) && account.pipeline_stages.exists?(id: id, kind: 'open'))
  end

  def valid_reentry_days?
    account.pipeline_reentry_days.is_a?(Integer) && account.pipeline_reentry_days.between?(1, 90)
  end
end
