import { mount } from '@vue/test-utils';
import TaskListTeamFilter from '../TaskListTeamFilter.vue';

it('closes the team menu with Escape and returns focus from an option', async () => {
  const wrapper = mount(TaskListTeamFilter, {
    attachTo: document.body,
    global: {
      config: {
        globalProperties: {
          $store: {
            getters: { 'teams/getTeams': [{ id: 7, name: 'Citas' }] },
          },
        },
      },
    },
  });
  try {
    const trigger = wrapper.get('button');
    await trigger.trigger('click');
    const option = wrapper.findAll('button').at(-1);
    option.element.focus();
    await option.trigger('keydown', { key: 'Escape' });
    expect(wrapper.findAll('button')).toHaveLength(1);
    expect(trigger.attributes('aria-expanded')).toBe('false');
    expect(document.activeElement).toBe(trigger.element);
    await trigger.trigger('click');
    await wrapper.findAll('button').at(-1).trigger('click');
    expect(wrapper.emitted('update:modelValue')).toEqual([[7]]);
    expect(wrapper.findAll('button')).toHaveLength(1);
  } finally {
    wrapper.unmount();
  }
});
