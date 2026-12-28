import { shallowMount } from '@vue/test-utils';
import ConversationTasksPanel from '../ConversationTasksPanel.vue';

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
