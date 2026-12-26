# What the "Experimental" section of Support tasks shows. Every state is decided here, the screen only draws it.
#
#   { available: true, mode: 'off', status: 'studying', reason: nil, goal_tenths: 8,
#     overall_tenths: 7, overall_attempts: 63, learned_conversations: 240,
#     ready_count: 2, labels_total: 4, labels: [{ label_id:, title:, color:, examples:, attempts:, tenths: 9, status: 'ready' }, ...] }
#
# `available` is false when the account cannot learn at all (no Captain, no provider key): the section is not shown.
# `reason` is 'few_labels' with fewer than two labels. `overall_tenths` is nil until there is an attempt: nothing is
# invented. Labels come ready first, then studying, then few examples.
class LabelLearning::Panel
  ORDER = { ready: 0, studying: 1, few_examples: 2 }.freeze

  def initialize(account)
    @account = account
  end

  def call
    return { available: false, mode: @account.label_suggestion_mode } unless LabelLearning::Eligibility.capable?(@account)

    stats = LabelLearning::StatsService.new(@account).call
    colors = @account.labels.pluck(:id, :color).to_h
    rows = stats[:labels].map { |row| label_row(row, colors) }.sort_by.with_index { |row, index| [ORDER[row[:status].to_sym], index] }
    base(stats).merge(ready_count: rows.count { |row| row[:status] == 'ready' }, labels_total: rows.size, labels: rows)
  end

  private

  def base(stats)
    {
      available: true,
      mode: @account.label_suggestion_mode,
      status: @account.label_suggestions_on? ? 'active' : 'studying',
      reason: @account.labels.count < LabelLearning::Rules::MIN_LABELS ? 'few_labels' : nil,
      goal_tenths: LabelLearning::Rules::GOAL_TENTHS,
      overall_tenths: tenths(stats[:overall_accuracy]),
      overall_attempts: stats[:overall_attempts],
      learned_conversations: stats[:learned_conversations]
    }
  end

  def label_row(row, colors)
    { label_id: row[:label_id], title: row[:title], color: colors[row[:label_id]], examples: row[:examples],
      attempts: row[:attempts], tenths: tenths(row[:accuracy]), status: row[:status].to_s }
  end

  def tenths(accuracy)
    accuracy&.*(10)&.round
  end
end
