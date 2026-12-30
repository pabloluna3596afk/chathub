import { shallowMount } from '@vue/test-utils';
import TaskActivityLog from '../TaskActivityLog.vue';
import Button from 'next/button/Button.vue';

describe('task activity history', () => {
  it('shows five recent changes, expands without losing notes and resets for another task', async () => {
    const events = Array.from({ length: 7 }, (_, index) => ({
      id: index + 1,
      eventType: 'created',
      createdAt: 1700000000 + index,
      user: { name: `Agent ${index + 1}` },
      metadata: {},
    }));
    events.push({
      id: 8,
      eventType: 'comment',
      createdAt: 1700000010,
      metadata: { comment: 'Keep this note' },
    });
    const wrapper = shallowMount(TaskActivityLog, {
      props: { taskId: 1, events },
      global: {
        stubs: { ActivitySection: { template: '<section><slot /></section>' } },
        config: {
          globalProperties: {
            $store: { getters: { 'internalTasks/getUIFlags': {} } },
          },
        },
      },
    });
    expect(wrapper.findAll('section').at(-1).findAll('p')).toHaveLength(5);
    expect(wrapper.text()).toContain('Keep this note');
    await wrapper.findComponent(Button).vm.$emit('click');
    expect(wrapper.findAll('section').at(-1).findAll('p')).toHaveLength(7);
    await wrapper.setProps({ taskId: 2 });
    expect(wrapper.findAll('section').at(-1).findAll('p')).toHaveLength(5);
    expect(events).toHaveLength(8);
    wrapper.unmount();
  });
});
