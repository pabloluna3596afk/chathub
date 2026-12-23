class Opportunities::ContactMerge
  def initialize(base_contact:, mergee_contact:)
    @base_contact = base_contact
    @mergee_contact = mergee_contact
  end

  def perform
    changed_ids = merge_opportunities
    ActiveRecord.after_all_transactions_commit do
      publish_merge_events(changed_ids) if base_contact.account.feature_enabled?('sales_pipeline')
    end
  end

  private

  attr_reader :base_contact, :mergee_contact, :retained_contact_opportunity_id

  def merge_opportunities
    Opportunity.transaction do
      base, mergee = lock_contacts
      validate_contacts(base, mergee)
      opportunities = locked_opportunities(base, mergee)
      discard_duplicate_open(opportunities)
      changed = Opportunity.where(account_id: base.account_id, contact_id: mergee.id).to_a
      changed.each { |opportunity| move_to_base_contact(opportunity) }
      retained_id = retained_contact_opportunity_id
      merged_ids = changed.map(&:id)
      merged_ids << retained_id if retained_id
      merged_ids.uniq
    end
  end

  def lock_contacts
    contacts = Contact.where(id: [base_contact.id, mergee_contact.id]).order(:id).lock.index_by(&:id)
    [contacts.fetch(base_contact.id), contacts.fetch(mergee_contact.id)]
  end

  def validate_contacts(base, mergee)
    raise ActiveRecord::RecordNotFound unless base.account_id == mergee.account_id
  end

  def move_to_base_contact(opportunity)
    opportunity.update!(contact: base_contact, updated_at: Time.current)
  end

  def locked_opportunities(base, mergee)
    opportunities = Opportunity.where(account_id: base.account_id, contact_id: [base.id, mergee.id]).order(:id).lock.to_a
    opportunities.group_by(&:contact_id).transform_values do |items|
      items.find { |item| item.status == 'open' }
    end
  end

  def discard_duplicate_open(opportunities)
    base_open = opportunities[base_contact.id]
    mergee_open = opportunities[mergee_contact.id]
    base_open = nil unless base_open&.status == 'open'
    mergee_open = nil unless mergee_open&.status == 'open'
    return unless base_open && mergee_open

    keep, discard = determine_survivor(base_open, mergee_open)
    @retained_contact_opportunity_id = keep.id
    record_merge_snapshot(keep, discard)
    discard.destroy!
  end

  def determine_survivor(base_open, mergee_open)
    [base_open, mergee_open].sort_by { |item| [item.pipeline_stage.position, item.updated_at] }.reverse
  end

  def record_merge_snapshot(keep, discard)
    keep.stage_changes.create!(account_id: keep.account_id, from_stage: keep.pipeline_stage,
                               from_stage_name: keep.pipeline_stage.name, to_stage: keep.pipeline_stage,
                               to_stage_name: keep.pipeline_stage.name, actor_type: 'system', reason: 'contact_merged',
                               metadata: merge_snapshot_metadata(discard))
  end

  def merge_snapshot_metadata(discard)
    { removed_opportunity_id: discard.id, removed_stage_id: discard.pipeline_stage_id,
      removed_stage_name: discard.pipeline_stage.name, removed_amount: discard.amount&.to_s, removed_currency: discard.currency }
  end

  def publish_merge_events(changed_ids)
    changed_ids.each do |id|
      opportunity = Opportunity.find_by(id: id)
      next unless opportunity

      Rails.configuration.dispatcher.dispatch(Events::Types::OPPORTUNITY_UPDATED, Time.zone.now,
                                              opportunity: opportunity, account: base_contact.account)
    end
  end
end
