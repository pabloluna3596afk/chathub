import { flushPromises, mount } from '@vue/test-utils';
import TaskKanban from '../TaskKanban.vue';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import { ref } from 'vue';

const board = vi.hoisted(() => ({
  drag: null,
  records: null,
  updating: null,
  editable: true,
  dispatch: null,
}));
vi.mock('dashboard/composables/useDragDrop', () => ({
  useDragDrop: options => {
    board.drag = options;
  },
}));
vi.mock('dashboard/composables/useInternalTaskPermissions', () => ({
  useInternalTaskPermissions: () => ({ canEdit: () => board.editable }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: (...args) => board.dispatch(...args) }),
  useMapGetter: key =>
    key.endsWith('getUIFlags') ? board.updating : board.records,
}));
vi.mock('dashboard/api/internalTasks', () => ({
  default: { getTasks: vi.fn() },
}));

const tasks = [
  {
    id: 42,
    title: 'Follow up',
    status: 'pending',
    assigned_to_id: 3,
    description: '',
    due_at: null,
    assigned_to: null,
    team: { id: 7, name: 'Sales' },
    conversation: { id: 9, contact: { name: 'Customer' } },
  },
];

const mountBoard = (options = {}) =>
  mount(TaskKanban, {
    ...options,
    global: {
      mocks: { $t: key => key },
      stubs: {
        TaskKanbanCard: {
          props: ['task'],
          template:
            '<article><button data-drag-trigger>{{ task.title }}</button></article>',
        },
        Spinner: true,
      },
    },
  });

describe('TaskKanban load errors', () => {
  beforeEach(() => {
    InternalTasksAPI.getTasks.mockReset();
    board.records = ref([]);
    board.updating = ref({ isUpdating: false });
    board.editable = true;
    board.dispatch = vi.fn(async (action, payload) => {
      if (action === 'internalTasks/fetchAccountTasks') {
        const { data } = await InternalTasksAPI.getTasks(payload);
        board.records.value = data.map(task => ({
          ...task,
          assignedToId: task.assigned_to_id,
        }));
      }
    });
  });

  it('shows a retry block after a failed initial load and recovers', async () => {
    InternalTasksAPI.getTasks
      .mockRejectedValueOnce(new Error('Network Error'))
      .mockResolvedValueOnce({ data: tasks });
    const wrapper = mountBoard();
    await flushPromises();

    expect(wrapper.get('[role="alert"]').text()).not.toContain('Network Error');
    expect(wrapper.find('article').exists()).toBe(false);
    expect(wrapper.get('[aria-busy="false"]').exists()).toBe(true);
    await wrapper.get('[role="alert"] button').trigger('click');
    await flushPromises();

    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
    expect(wrapper.get('article').text()).toBe('Follow up');
    expect(InternalTasksAPI.getTasks).toHaveBeenCalledTimes(2);
    wrapper.unmount();
  });

  it('shows a useful server message without exposing transport errors', async () => {
    InternalTasksAPI.getTasks.mockRejectedValueOnce({
      message: 'Request failed with status code 500',
      response: {
        data: { message: 'The task service is temporarily offline.' },
      },
    });
    const wrapper = mountBoard();
    await flushPromises();

    expect(wrapper.get('[role="alert"]').text()).toContain(
      'The task service is temporarily offline.'
    );
    expect(wrapper.get('[role="alert"]').text()).not.toContain(
      'status code 500'
    );
    wrapper.unmount();
  });

  it('keeps the retry notice visible and disabled while the request is pending', async () => {
    let reject;
    InternalTasksAPI.getTasks
      .mockRejectedValueOnce(new Error('Network Error'))
      .mockImplementationOnce(
        () =>
          new Promise((resolve, rejectRequest) => {
            reject = rejectRequest;
          })
      );
    const wrapper = mountBoard();
    await flushPromises();

    await wrapper.get('[role="alert"] button').trigger('click');
    await flushPromises();

    expect(wrapper.get('[role="alert"]').exists()).toBe(true);
    expect(
      wrapper.get('[role="alert"] button').attributes('disabled')
    ).toBeDefined();
    reject(new Error('Network Error'));
    await flushPromises();
    expect(
      wrapper.get('[role="alert"] button').attributes('disabled')
    ).toBeUndefined();
    wrapper.unmount();
  });

  it('uses a compact notice after a successful empty load fails to refresh', async () => {
    InternalTasksAPI.getTasks
      .mockResolvedValueOnce({ data: [] })
      .mockRejectedValueOnce(new Error('Network Error'));
    const wrapper = mountBoard();
    await flushPromises();
    await wrapper.vm.refresh();
    await flushPromises();

    expect(wrapper.get('[role="alert"]').classes()).toContain('bg-n-ruby-3');
    wrapper.unmount();
  });

  it('keeps cards and selected team after refresh failure and retries with the same filters', async () => {
    InternalTasksAPI.getTasks
      .mockResolvedValueOnce({ data: tasks })
      .mockResolvedValueOnce({ data: tasks });
    const wrapper = mountBoard();
    await flushPromises();
    await wrapper.setProps({ filters: { team_id: 7, assigned_to: 'me' } });
    await flushPromises();
    InternalTasksAPI.getTasks
      .mockRejectedValueOnce(new Error('Refresh failed'))
      .mockResolvedValueOnce({ data: tasks });
    await wrapper.vm.refresh();
    await flushPromises();

    expect(wrapper.get('[role="alert"]').text()).not.toContain(
      'Refresh failed'
    );
    expect(wrapper.get('[role="alert"]').classes()).toContain('bg-n-ruby-3');
    expect(wrapper.get('article').text()).toBe('Follow up');
    const failedRequest = InternalTasksAPI.getTasks.mock.calls[2][0];
    expect(failedRequest).toEqual({ team_id: 7, assigned_to: 'me' });
    await wrapper.get('[role="alert"] button').trigger('click');
    await flushPromises();
    expect(InternalTasksAPI.getTasks.mock.calls[3][0]).toEqual(failedRequest);
    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
    wrapper.unmount();
  });

  it('hides the loading skeleton from assistive technology while the first request is pending', async () => {
    let resolve;
    InternalTasksAPI.getTasks.mockImplementation(
      () =>
        new Promise(done => {
          resolve = done;
        })
    );
    const wrapper = mountBoard();
    await flushPromises();
    const skeleton = wrapper.get('[aria-hidden="true"][inert]');
    expect(skeleton.exists()).toBe(true);
    expect(wrapper.get('[aria-busy="true"]').exists()).toBe(true);
    resolve({ data: tasks });
    await flushPromises();
    wrapper.unmount();
  });
});

describe('TaskKanban shared drag', () => {
  beforeEach(() => {
    board.records = ref([
      { id: 42, title: 'Follow up', status: 'pending', assignedToId: 3 },
    ]);
    board.updating = ref({ isUpdating: false });
    board.editable = true;
    board.dispatch = vi.fn().mockResolvedValue(undefined);
  });

  it('uses the shared piece without enabling manual ordering', async () => {
    const wrapper = mountBoard();
    await flushPromises();
    expect(board.drag.reorderWithinGroup).toBe(false);
    const item = board.drag.getItems()[0];
    expect(item.group).toBe('pending');
    expect(item.disabled).toEqual({ draggable: false, droppable: true });
    board.editable = false;
    expect(board.drag.getItems()[0].disabled.draggable).toBe(true);
    wrapper.unmount();
  });

  it('rejects unassigned and same-column destinations before dropping', async () => {
    const wrapper = mountBoard();
    await flushPromises();
    const source = { data: { task: board.records.value[0] } };
    const zones = board.drag.getZones();
    expect(
      zones.find(zone => zone.data.group === 'unassigned').accept(source)
    ).toBe(false);
    expect(
      zones.find(zone => zone.data.group === 'pending').accept(source)
    ).toBe(false);
    expect(
      zones.find(zone => zone.data.group === 'completed').accept(source)
    ).toBe(true);
    board.editable = false;
    expect(
      zones.find(zone => zone.data.group === 'completed').accept(source)
    ).toBe(false);
    wrapper.unmount();
  });

  it('does not assign someone when moving an unassigned card', async () => {
    board.records.value[0].assignedToId = null;
    const wrapper = mountBoard();
    await flushPromises();
    const source = { data: { task: board.records.value[0] } };
    const zones = board.drag.getZones();
    expect(
      zones.find(zone => zone.data.group === 'pending').accept(source)
    ).toBe(false);
    expect(
      zones.find(zone => zone.data.group === 'in_progress').accept(source)
    ).toBe(false);
    expect(
      zones.find(zone => zone.data.group === 'completed').accept(source)
    ).toBe(true);
    wrapper.unmount();
  });

  it('marks prohibited columns while dragging and clears them on cancel', async () => {
    const wrapper = mountBoard();
    await flushPromises();
    board.drag.onDragStart({ task: board.records.value[0] });
    await flushPromises();
    expect(
      wrapper.get('[data-task-column="unassigned"]').attributes('aria-disabled')
    ).toBe('true');
    expect(
      wrapper.get('[data-task-column="completed"]').attributes('aria-disabled')
    ).toBe('false');
    board.drag.onDragEnd({ canceled: true });
    await flushPromises();
    expect(
      wrapper.get('[data-task-column="unassigned"]').attributes('aria-disabled')
    ).toBeUndefined();
    wrapper.unmount();
  });
});

describe('TaskKanban keyboard focus', () => {
  it.each(['saved', 'failed', 'canceled'])(
    'keeps focus on the card after a %s move',
    async result => {
      board.records = ref([
        { id: 42, title: 'Follow up', status: 'pending', assignedToId: 3 },
      ]);
      board.updating = ref({ isUpdating: false });
      board.editable = true;
      board.dispatch = vi.fn(async action => {
        if (action === 'internalTasks/updateTask') {
          board.records.value = [
            { ...board.records.value[0], status: 'in_progress' },
          ];
          await flushPromises();
          if (result === 'failed') {
            board.records.value = [
              { ...board.records.value[0], status: 'pending' },
            ];
            throw new Error('Rejected');
          }
          return { status: 'in_progress', events: [] };
        }
        return undefined;
      });
      const wrapper = mountBoard({ attachTo: document.body });
      await flushPromises();
      const source = wrapper.get('[data-task-id="42"] button');
      source.element.focus();
      expect(source.element.matches(':focus-visible')).toBe(true);
      board.drag.onDragStart(
        { task: board.records.value[0] },
        new KeyboardEvent('keydown', { code: 'Space' })
      );
      source.element.blur();
      if (result === 'canceled') board.drag.onDragEnd({ canceled: true });
      else await board.drag.onDrop({ id: 42, toGroup: 'in_progress' });
      await flushPromises();
      const group = result === 'saved' ? 'in_progress' : 'pending';
      expect(document.activeElement).toBe(
        wrapper.get(`[data-task-column="${group}"] [data-task-id="42"] button`)
          .element
      );
      wrapper.unmount();
    }
  );
});
