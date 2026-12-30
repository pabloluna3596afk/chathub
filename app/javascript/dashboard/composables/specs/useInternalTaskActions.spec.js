import { ref } from 'vue';
import { useInternalTaskActions } from '../useInternalTaskActions';
import InternalTasksAPI from 'dashboard/api/internalTasks';

const actions = vi.hoisted(() => ({
  dispatch: vi.fn(),
  alert: vi.fn(),
  flags: null,
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({
  useAlert: (...args) => actions.alert(...args),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: (...args) => actions.dispatch(...args) }),
  useMapGetter: () => actions.flags,
}));
vi.mock('dashboard/api/internalTasks', () => ({ default: { get: vi.fn() } }));

beforeEach(() => {
  actions.flags = ref({ isUpdating: false });
});

describe('shared task status changes', () => {
  it('updates only status optimistically and offers Undo to both list and board', async () => {
    const task = ref({ id: 42, status: 'pending', conversation: { id: 9 } });
    const updated = {
      id: 42,
      status: 'in_progress',
      events: [{ id: 5, event_type: 'status_changed' }],
    };
    actions.dispatch.mockResolvedValue(updated);
    InternalTasksAPI.get.mockResolvedValue({
      data: { ...updated, priority: 'urgent' },
    });
    const { changeStatus } = useInternalTaskActions(task);
    await changeStatus('in_progress');
    expect(actions.dispatch).toHaveBeenCalledWith('internalTasks/updateTask', {
      taskId: 42,
      conversationId: 9,
      payload: { status: 'in_progress' },
      optimisticData: { status: 'in_progress' },
    });
    const undo = actions.alert.mock.calls[0][1];
    expect(undo.message).toBe('INTERNAL_TASKS.EDITOR.UNDO');
    await undo.onClick();
    expect(actions.dispatch).toHaveBeenLastCalledWith(
      'internalTasks/updateTask',
      {
        taskId: 42,
        conversationId: 9,
        payload: { status: 'pending' },
        optimisticData: { status: 'pending' },
      }
    );
  });

  it('undoes completion using its server event even when filters removed the card', async () => {
    const task = ref({ id: 42, status: 'pending' });
    actions.dispatch.mockResolvedValue({
      id: 42,
      status: 'completed',
      events: [{ id: 8, event_type: 'completed' }],
    });
    const { changeStatus } = useInternalTaskActions(task);
    await changeStatus('completed');
    await actions.alert.mock.calls[0][1].onClick();
    expect(actions.dispatch).toHaveBeenLastCalledWith(
      'internalTasks/undoTask',
      {
        taskId: 42,
        conversationId: undefined,
        completionEventId: 8,
      }
    );
    expect(InternalTasksAPI.get).not.toHaveBeenCalled();
  });

  it('does not undo a later status event, even when its value matches', async () => {
    const task = ref({ id: 42, status: 'pending' });
    actions.dispatch.mockResolvedValue({
      id: 42,
      status: 'in_progress',
      events: [{ id: 5, event_type: 'status_changed' }],
    });
    InternalTasksAPI.get.mockResolvedValue({
      data: {
        status: 'in_progress',
        events: [{ id: 6, event_type: 'status_changed' }],
      },
    });
    const { changeStatus } = useInternalTaskActions(task);
    await changeStatus('in_progress');
    await actions.alert.mock.calls[0][1].onClick();
    expect(actions.dispatch).toHaveBeenCalledTimes(1);
    expect(actions.alert).toHaveBeenLastCalledWith(
      'INTERNAL_TASKS.ERRORS.STALE'
    );
  });

  it('reports a failed save and leaves rollback to the store', async () => {
    const task = ref({ id: 42, status: 'pending' });
    actions.dispatch.mockRejectedValue(new Error('Network error'));
    const { changeStatus } = useInternalTaskActions(task);
    expect(await changeStatus('in_progress')).toBeNull();
    expect(task.value.status).toBe('pending');
    expect(actions.alert).toHaveBeenLastCalledWith(
      'INTERNAL_TASKS.ERRORS.SAVE'
    );
  });

  it('does not send a duplicate change while saving', async () => {
    actions.flags.value.isUpdating = true;
    const { changeStatus } = useInternalTaskActions(
      ref({ id: 42, status: 'pending' })
    );
    await changeStatus('in_progress');
    expect(actions.dispatch).not.toHaveBeenCalled();
  });
});
