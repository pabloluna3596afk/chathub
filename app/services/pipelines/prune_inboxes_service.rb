class Pipelines::PruneInboxesService
  pattr_initialize [:account!]

  def perform
    account.with_lock do
      ids = account.pipeline_auto_create_inbox_ids
      return unless ids.is_a?(Array) && ids.all? { |id| id.is_a?(Integer) && id.positive? }

      existing_ids = account.inboxes.where(id: ids).pluck(:id)
      remaining_ids = ids.select { |id| existing_ids.include?(id) }
      account.update!(pipeline_auto_create_inbox_ids: remaining_ids) unless remaining_ids == ids
    end
  end
end
