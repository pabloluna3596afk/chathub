module Captain::UsageBreakdownRows
  private

  # Several usage groups are shown as one row, so the screen has fewer lines and the sum stays the same.
  def merge_rows(features)
    tasks = Captain::UsageBreakdownBuilder::SUPPORT_TASKS
    features.group_by { |feature| tasks.fetch(feature[:feature])[:row] || feature[:feature] }.map do |row, parts|
      next parts.first if parts.one? && parts.first[:feature] == row

      merged_row(row, parts)
    end
  end

  def merged_row(row, parts)
    title = I18n.t("captain.usage_breakdown.tasks.#{row}.title")
    parts.first.merge(
      feature: row, name: title, title: title,
      description: I18n.t("captain.usage_breakdown.tasks.#{row}.description"),
      operations: parts.sum { |part| part[:operations] }, units: parts.sum { |part| part[:units] },
      last_used_at: parts.pluck(:last_used_at).compact.max
    )
  end
end
