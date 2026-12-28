class InternalTask < ApplicationRecord
  STATUSES = %w[pending in_progress blocked waiting_external completed cancelled].freeze
  PRIORITIES = %w[normal high urgent].freeze
  OPEN_STATUSES = %w[pending in_progress blocked waiting_external].freeze

  belongs_to :account
  belongs_to :conversation
  belongs_to :task_template, optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :assigned_to, class_name: 'User', optional: true
  belongs_to :team, optional: true
  belongs_to :source_message, class_name: 'Message', optional: true
  belongs_to :depends_on_task, class_name: 'InternalTask', optional: true
  has_many :dependent_tasks, class_name: 'InternalTask', foreign_key: :depends_on_task_id, inverse_of: :depends_on_task, dependent: :nullify
  has_many :events, class_name: 'InternalTaskEvent', dependent: :destroy_async

  validates :title, presence: true
  validates :created_by, presence: true, unless: -> { metadata['created_by_type'] == 'system' }
  validates :status, inclusion: { in: STATUSES }
  validates :priority, inclusion: { in: PRIORITIES }
  validate :source_message_belongs_to_conversation
  validate :depends_on_belongs_to_account
  validate :assigned_to_belongs_to_account, if: :will_save_change_to_assigned_to_id?
  validate :team_belongs_to_account, if: :will_save_change_to_team_id?
  validate :assignee_can_access_inbox, if: :will_save_change_to_assigned_to_id?

  before_validation :ensure_account_id
  before_save :set_completed_at, if: :will_save_change_to_status?
  before_save :set_due_notification, if: :will_save_change_to_due_at?
  before_update :capture_previous_assignment
  after_create_commit :record_created_event, :dispatch_created_event
  after_update_commit :record_update_events, :dispatch_updated_event

  scope :open, -> { where(status: OPEN_STATUSES) }
  scope :for_user, ->(user) { where(assigned_to_id: user.id) }
  scope :for_team, ->(team_id) { where(team_id: team_id) }
  scope :unclaimed, -> { where(assigned_to_id: nil) }
  scope :overdue, -> { where('due_at < ?', Time.current).where(status: OPEN_STATUSES) }

  def open?
    OPEN_STATUSES.include?(status)
  end

  def source_message_visible_to?(user)
    return false unless source_message
    return true unless source_message.private?

    Conversations::PrivateNoteVisibility.allowed?(user: user, message: source_message)
  end

  def push_event_data(include_events: false)
    InternalTasks::EventPayload.new(self).as_json(include_events: include_events)
  end

  def dispatch_created_event
    Rails.configuration.dispatcher.dispatch(Events::Types::INTERNAL_TASK_CREATED, Time.zone.now, internal_task: self)
  end

  def dispatch_updated_event
    previous_assignment = @previous_assignment
    @previous_assignment = nil
    Rails.configuration.dispatcher.dispatch(Events::Types::INTERNAL_TASK_UPDATED, Time.zone.now,
                                            internal_task: self, previous_assignment: previous_assignment)
  end

  private

  def set_due_notification
    self.due_notification_at = due_at
  end

  def capture_previous_assignment
    @previous_assignment = if will_save_change_to_assigned_to_id? || will_save_change_to_team_id?
                             { assigned_to_id: assigned_to_id_in_database, team_id: team_id_in_database }
                           end
  end

  def assignee_can_access_inbox
    return if assigned_to_id.blank? || !conversation
    return if InternalTasks::Recipients.eligible(conversation, inbox_only: true).any? { |user| user.id == assigned_to_id }

    errors.add(:assigned_to_id, I18n.t('internal_tasks.errors.assignee_access'))
  end

  def set_completed_at
    self.completed_at = open? ? nil : Time.current
  end

  def ensure_account_id
    self.account_id = conversation&.account_id
  end

  def source_message_belongs_to_conversation
    return if source_message_id.blank?

    errors.add(:source_message_id, 'must belong to the same conversation') if source_message&.conversation_id != conversation_id
  end

  def depends_on_belongs_to_account
    return if depends_on_task_id.blank?

    errors.add(:depends_on_task_id, 'must belong to the same account') if depends_on_task&.account_id != account_id
  end

  def assigned_to_belongs_to_account
    return if assigned_to_id.blank? || account.users.exists?(id: assigned_to_id)

    errors.add(:assigned_to_id, 'must belong to the same account')
  end

  def team_belongs_to_account
    return if team_id.blank? || account.teams.exists?(id: team_id)

    errors.add(:team_id, 'must belong to the same account')
  end

  def record_created_event
    InternalTaskEvent.record!(task: self, user: created_by, event_type: 'created', metadata: creation_metadata)
  end

  def record_update_events
    InternalTasks::EventRecorder.new(task: self, user: Current.user, changes: saved_changes.dup).perform
  end

  def creation_metadata
    {
      title: title,
      team_id: team_id,
      assigned_to_id: assigned_to_id,
      task_template_id: task_template_id,
      source_message_id: source_message_id
    }
  end
end
