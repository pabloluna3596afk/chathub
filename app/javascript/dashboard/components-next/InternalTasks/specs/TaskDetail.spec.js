import { shallowMount, flushPromises } from '@vue/test-utils';
import { reactive } from 'vue';
import TaskDetail from '../TaskDetail.vue';
import TaskAssignmentPicker from '../TaskAssignmentPicker.vue';
import TaskStatusPicker from '../TaskStatusPicker.vue';
import TaskActivityLog from '../TaskActivityLog.vue';
import InternalTasksAPI from 'dashboard/api/internalTasks';

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: 3 } }),
}));
vi.mock('dashboard/api/internalTasks', () => ({
  default: { getContext: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

describe('editable task detail', () => {
  it('reserves unknown assignment, notes and activity until their requests finish', async () => {
    const task = {
      id: 42,
      title: 'Review invoice',
      status: 'pending',
      assignedToId: 9,
      teamId: null,
      conversation: { id: 8, contactName: 'Ana' },
    };
    const flags = reactive({ isFetchingTask: true });
    let finishTask;
    let finishContext;
    const dispatch = vi.fn().mockReturnValue(
      new Promise(resolve => {
        finishTask = resolve;
      })
    );
    InternalTasksAPI.getContext.mockReturnValue(
      new Promise(resolve => {
        finishContext = resolve;
      })
    );
    const wrapper = shallowMount(TaskDetail, {
      props: { taskId: 42 },
      global: {
        config: {
          globalProperties: {
            $store: {
              dispatch,
              getters: {
                'internalTasks/getSelectedTask': task,
                'internalTasks/getUIFlags': flags,
                'internalTasks/getTimezone': 'America/Guayaquil',
              },
            },
          },
        },
      },
    });
    expect(wrapper.findComponent(TaskAssignmentPicker).exists()).toBe(false);
    expect(wrapper.findComponent(TaskActivityLog).exists()).toBe(false);
    expect(wrapper.findAll('.bg-n-alpha-2')).toHaveLength(3);
    finishTask(task);
    flags.isFetchingTask = false;
    await flushPromises();
    expect(wrapper.findComponent(TaskAssignmentPicker).exists()).toBe(false);
    expect(wrapper.findComponent(TaskActivityLog).exists()).toBe(true);
    finishContext({ data: { agents: [{ id: 9, name: 'Ana' }], teams: [] } });
    await flushPromises();
    expect(wrapper.findComponent(TaskAssignmentPicker).props('agents')).toEqual(
      [{ id: 9, name: 'Ana' }]
    );
    expect(wrapper.findAll('.bg-n-alpha-2')).toHaveLength(0);
    wrapper.unmount();
  });

  it('loads the URL task and saves assignment and state in place', async () => {
    const task = {
      id: 42,
      title: 'Review invoice',
      status: 'pending',
      conversation: { id: 8, contactName: 'Ana' },
      events: [],
    };
    const dispatch = vi.fn().mockResolvedValue(task);
    InternalTasksAPI.getContext.mockResolvedValue({
      data: { agents: [], teams: [] },
    });
    const wrapper = shallowMount(TaskDetail, {
      props: { taskId: '42' },
      global: {
        stubs: { RecordDetails: false },
        config: {
          globalProperties: {
            $store: {
              dispatch,
              getters: {
                'internalTasks/getSelectedTask': task,
                'internalTasks/getUIFlags': {},
                'internalTasks/getTimezone': 'America/Guayaquil',
              },
            },
          },
        },
      },
    });
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('internalTasks/fetchTask', {
      taskId: '42',
    });
    wrapper
      .findComponent(TaskAssignmentPicker)
      .vm.$emit('update:modelValue', { assignedToId: 9, teamId: null });
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('internalTasks/updateTask', {
      taskId: 42,
      conversationId: 8,
      payload: { assigned_to_id: 9, team_id: null },
    });
    wrapper.findComponent(TaskStatusPicker).vm.$emit('change', {
      status: 'blocked',
      blocked_reason: 'Missing invoice',
    });
    await flushPromises();
    expect(dispatch).toHaveBeenLastCalledWith('internalTasks/updateTask', {
      taskId: 42,
      conversationId: 8,
      payload: { status: 'blocked', blocked_reason: 'Missing invoice' },
    });
    expect(wrapper.emitted('updated')).toHaveLength(2);
    expect(wrapper.find('router-link').exists()).toBe(true);
    wrapper.unmount();
  });
});
