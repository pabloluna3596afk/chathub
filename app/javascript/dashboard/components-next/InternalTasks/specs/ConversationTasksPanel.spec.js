import { shallowMount, flushPromises } from '@vue/test-utils';
import ConversationTasksPanel from '../ConversationTasksPanel.vue';

vi.mock('dashboard/api/internalTasks', () => ({
  default: { getTasks: vi.fn() },
}));
import InternalTasksAPI from 'dashboard/api/internalTasks';

describe('ConversationTasksPanel', () => {
  it('loads tasks again when navigating to a different conversation', async () => {
    const dispatch = vi.fn(() => Promise.resolve());
    const wrapper = shallowMount(ConversationTasksPanel, {
      props: { conversationId: 11 },
      global: {
        config: {
          globalProperties: {
            $store: {
              dispatch,
              getters: {
                'internalTasks/getUIFlags': {},
                'internalTasks/getConversationTasks': () => [],
              },
            },
          },
        },
      },
    });

    expect(dispatch).toHaveBeenCalledWith(
      'internalTasks/fetchConversationTasks',
      {
        conversationId: 11,
      }
    );
    await wrapper.setProps({ conversationId: 12 });
    expect(dispatch).toHaveBeenCalledWith(
      'internalTasks/fetchConversationTasks',
      {
        conversationId: 12,
      }
    );
    wrapper.unmount();
  });
});

it('uses exact contact filtering and the server total, and hides creation without a conversation', async () => {
  InternalTasksAPI.getTasks.mockResolvedValue({
    data: [{ id: 1, title: 'Visible task', conversation: { id: 7 } }],
    headers: { 'x-total-count': '137' },
  });
  const wrapper = shallowMount(ConversationTasksPanel, {
    props: { contactId: 9 },
    global: {
      mocks: { $t: key => key },
      config: {
        globalProperties: {
          $store: {
            dispatch: vi.fn(),
            getters: { 'internalTasks/getUIFlags': {} },
          },
        },
      },
    },
  });
  await flushPromises();
  expect(InternalTasksAPI.getTasks).toHaveBeenCalledWith(
    { contact_id: 9, page: 1 },
    { signal: expect.any(AbortSignal) }
  );
  expect(wrapper.text()).toContain('137');
  expect(
    wrapper
      .findAllComponents({ name: 'Button' })
      .some(button => button.props('label') === 'INTERNAL_TASKS.PANEL.NEW')
  ).toBe(false);
  expect(wrapper.text()).toContain('CONTACTS_LAYOUT.DETAILS.NO_CONVERSATION');
  wrapper.unmount();
});
