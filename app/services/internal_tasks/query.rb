class InternalTasks::Query
  SORT_COLUMNS = {
    'title' => 'internal_tasks.title', 'client' => 'contacts.name', 'due' => 'internal_tasks.due_at',
    'priority' => "CASE internal_tasks.priority WHEN 'urgent' THEN 0 WHEN 'high' THEN 1 ELSE 2 END",
    'status' => 'internal_tasks.status', 'assignee' => 'COALESCE(users.name, teams.name)', 'updated' => 'internal_tasks.updated_at'
  }.freeze

  def initialize(scope:, params:, user:, timezone: 'UTC')
    @scope = params[:contact_id].present? ? scope.joins(:conversation).where(conversations: { contact_id: params[:contact_id] }) : scope
    @params = params
    @user = user
    @timezone = timezone
  end

  def filtered
    tasks = @scope.where(status: statuses)
    tasks = tasks.where(team_id: @params[:team_id].split(',')) if @params[:team_id].present?
    tasks = tasks.where(priority: @params[:priority].split(',')) if @params[:priority].present?
    tasks = tasks.overdue if @params[:overdue] == 'true'
    tasks = tasks.where(conversation_id: @params[:conversation_id]) if @params[:conversation_id].present?
    if @params[:q].present?
      tasks = tasks.joins(conversation: :contact)
                   .where('internal_tasks.title ILIKE :q OR contacts.name ILIKE :q', q: "%#{InternalTask.sanitize_sql_like(@params[:q])}%")
    end
    tasks
  end

  def perform
    tasks = filtered
    tasks = tasks.for_user(@user) if @params[:assigned_to] == 'me'
    tasks = tasks.unclaimed if @params[:unclaimed] == 'true'
    tasks
  end

  def counts
    tasks = @scope.open
    { mine: tasks.for_user(@user).count, unclaimed: tasks.unclaimed.count, all: tasks.count }
  end

  def my_open_summary
    now = Time.current
    columns = [
      'COUNT(*)',
      InternalTask.sanitize_sql_array(['COUNT(*) FILTER (WHERE due_at < ?)', now]),
      "COUNT(*) FILTER (WHERE priority = 'urgent')",
      InternalTask.sanitize_sql_array(['MIN(due_at) FILTER (WHERE due_at >= ?)', now])
    ]
    total, overdue, urgent, next_due_at = @scope.open.for_user(@user).pick(*columns.map { |column| Arel.sql(column) })
    { total: total, overdue: overdue, urgent: urgent, next_due_at: next_due_at }
  end

  def ordered(tasks)
    sort = @params[:sort].presence || 'due'
    tasks = tasks.left_joins(conversation: :contact) if sort == 'client'
    tasks = tasks.left_joins(:assigned_to, :team) if sort == 'assignee'
    direction = @params[:order] == '-' ? 'DESC' : 'ASC'
    tasks.order(Arel.sql("#{SORT_COLUMNS.fetch(sort)} #{direction} NULLS LAST"), :id)
  end

  def groups
    sql = <<~SQL.squish
      CASE WHEN internal_tasks.due_at IS NULL THEN 'no_date'
      WHEN internal_tasks.due_at < ? THEN 'overdue'
      WHEN internal_tasks.due_at <= ? THEN 'today' ELSE 'upcoming' END
    SQL
    expression = InternalTask.sanitize_sql_array([sql, Time.current, Time.current.in_time_zone(@timezone).end_of_day])
    perform.group(Arel.sql(expression)).count
  end

  private

  def statuses
    @params[:status].present? ? @params[:status].split(',') : InternalTask::OPEN_STATUSES
  end
end
