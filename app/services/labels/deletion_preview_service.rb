class Labels::DeletionPreviewService
  pattr_initialize [:account!, :labels!]

  def perform
    {
      labels: labels.map { |label| { id: label.id, title: label.title } },
      contacts: account.contacts.tagged_with(titles, any: true).distinct.count,
      conversations: account.conversations.tagged_with(titles, any: true).distinct.count,
      automations: referencing_records(account.automation_rules, [:conditions, :actions]),
      macros: referencing_records(account.macros, [:actions])
    }
  end

  private

  def titles
    @titles ||= labels.map(&:title)
  end

  def referencing_records(records, fields)
    records.filter_map do |record|
      next unless fields.any? { |field| references?(record.public_send(field)) }

      { id: record.id, name: record.name }
    end
  end

  def references?(entries)
    entries.any? do |entry|
      values = if Labels::UpdateService::LABEL_ATTRIBUTES.include?(entry['attribute_key'])
                 entry['values']
               elsif Labels::UpdateService::LABEL_ACTIONS.include?(entry['action_name'])
                 entry['action_params']
               end
      values.is_a?(Array) && values.intersect?(titles)
    end
  end
end
