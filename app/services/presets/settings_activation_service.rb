class Presets::SettingsActivationService
  class Unavailable < StandardError; end

  ASSOCIATIONS = { 'attributes' => :custom_attribute_definitions, 'labels' => :labels, 'macros' => :macros,
                   'canned_responses' => :canned_responses }.freeze
  FEATURES = { 'attributes' => 'custom_attributes', 'labels' => 'labels', 'macros' => 'macros',
               'canned_responses' => 'canned_responses' }.freeze
  SETTINGS_KEY = 'settings_presets'.freeze

  def initialize(account:, user:, area:)
    @account = account
    @user = user
    @area = area
  end

  def catalog
    ensure_available!
    catalog_items.map do |item|
      resources = item[:resources].map { |resource| preview(resource) }
      item.merge(resources: resources, installed: resources.last[:exists])
    end
  end

  def activate(ids)
    @account.with_lock do
      ensure_available!
      resources = resources_for(ids)
      ensure_macro_capacity!(resources)
      @identities = @account.settings.fetch(SETTINGS_KEY, {}).deep_dup
      results = activate_resources(resources)
      @account.update!(settings: @account.settings.merge(SETTINGS_KEY => @identities))
      results
    end
  end

  private

  def catalog_items
    Presets::SettingsCatalog.items(@area, locale: account_locale)
  end

  def account_locale
    @account.locale.to_s.start_with?('es') ? 'es' : 'en'
  end

  def resources_for(ids)
    selected = catalog_items.select { |item| ids.include?(item[:id]) }
    resources = selected.flat_map do |item|
      primary = item[:resources].last
      existing(primary) ? [primary] : item[:resources]
    end
    resources.uniq { |resource| [resource[:kind], resource[:key]] }
  end

  def activate_resources(resources)
    resolved = {}
    resources.map do |resource|
      record = existing(resource)
      created = record.nil?
      record ||= create(resource, resolved)
      resolved[[resource[:kind], resource[:key]]] = record
      @identities[identity(resource)] = record.id
      { kind: resource[:kind], id: record.id, created: created }
    end
  end

  def ensure_available!
    features = [FEATURES.fetch(@area)]
    features << 'labels' if @area == 'macros'
    raise Unavailable, I18n.t('settings_presets.unavailable') unless features.all? { |feature| @account.feature_enabled?(feature) }
  end

  def ensure_macro_capacity!(resources)
    count = resources.count { |resource| resource[:kind] == 'macros' && existing(resource).nil? }
    return if count.zero?

    limit = @account.plan_limit(:max_macros)
    raise Unavailable, I18n.t('settings_presets.limit') if limit && @account.macros.count + count > limit
  end

  def identity(resource)
    "#{resource[:kind]}:#{resource[:key]}"
  end

  def existing(resource)
    relation = @account.public_send(ASSOCIATIONS.fetch(resource[:kind]))
    relation = relation.where(visibility: 'global').or(relation.where(created_by_id: @user.id)) if resource[:kind] == 'macros'
    id = @account.settings.fetch(SETTINGS_KEY, {})[identity(resource)]
    legacy_key = Presets::SettingsCatalog::LEGACY_ATTRIBUTE_KEYS[resource[:key]] if resource[:kind] == 'attributes'
    id ||= @account.settings.fetch(SETTINGS_KEY, {})["attributes:#{legacy_key}"] if legacy_key
    record = relation.find_by(id: id) if id
    return record if record

    existing_by_attributes(relation, resource)
  end

  def existing_by_attributes(relation, resource)
    attributes = resource[:attributes]
    case resource[:kind]
    when 'attributes'
      model = attributes.fetch(:attribute_model)
      record = relation.find_by(attribute_key: attributes.fetch(:attribute_key), attribute_model: model)
      legacy_key = Presets::SettingsCatalog::LEGACY_ATTRIBUTE_KEYS[resource[:key]]
      record || (relation.find_by(attribute_key: legacy_key, attribute_model: model) if legacy_key)
    when 'labels' then relation.find_by(title: [attributes.fetch(:title), *resource[:aliases]].uniq)
    when 'macros' then relation.where('LOWER(name) = ?', attributes.fetch(:name).downcase).first
    when 'canned_responses' then relation.find_by(short_code: [attributes.fetch(:short_code), *resource[:aliases]].uniq)
    end
  end

  def preview(resource)
    record = existing(resource)
    resource.merge(exists: record.present?, record_id: record&.id, existing_name: record && display_name(resource[:kind], record))
  end

  def display_name(kind, record)
    case kind
    when 'attributes' then record.attribute_display_name
    when 'labels' then record.title
    when 'macros' then record.name
    when 'canned_responses' then record.short_code
    end
  end

  def create(resource, resolved)
    attributes = resource[:attributes].deep_dup
    case resource[:kind]
    when 'macros'
      label = resolved.fetch(['labels', resource.fetch(:label_key)])
      attributes[:actions].unshift(action_name: 'add_label', action_params: [label.title])
      attributes[:created_by_id] = @user.id
      attributes[:updated_by_id] = @user.id
    when 'canned_responses'
      attributes[:created_by_id] = @user.id
    end
    record = @account.public_send(ASSOCIATIONS.fetch(resource[:kind])).new(attributes)
    record.apply_create_rules(@user) if resource[:kind] == 'canned_responses'
    record.save!
    record
  end
end
