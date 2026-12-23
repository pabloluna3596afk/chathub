import { nextTick } from 'vue';
import { mount } from '@vue/test-utils';
import MenuItem from './MenuItem.vue';

describe('MenuItem', () => {
  it('aligns menu content to the start and keeps labels on one line', () => {
    const wrapper = mount(MenuItem, {
      slots: { default: '<span>Sort by activity</span>' },
    });

    expect(wrapper.classes()).toContain('justify-start');
    expect(wrapper.classes()).toContain('text-start');
    expect(wrapper.classes()).toContain('whitespace-nowrap');
    expect(wrapper.text()).toBe('Sort by activity');
  });

  it('emits click events', async () => {
    const wrapper = mount(MenuItem);
    await wrapper.trigger('click');
    expect(wrapper.emitted('click')).toHaveLength(1);
  });

  it('always explains a disabled action but shows a repeated label only when it is cut', async () => {
    const tooltips = {};
    const mountItem = (title, chatMenu) =>
      mount(MenuItem, {
        props: { chatMenu, title, disabled: true },
        slots: { default: '<span>Resolve</span>' },
        global: {
          directives: {
            tooltip: (_, { value }) => {
              tooltips[value.content] = value.disabled;
            },
          },
        },
      });
    const [reason, plainReason, label] = [
      mountItem('Save first', true),
      mountItem('Choose a team', false),
      mountItem('Resolve', true),
    ];
    await nextTick();

    expect(tooltips).toEqual({
      'Save first': false,
      'Choose a team': false,
      Resolve: true,
    });
    expect(reason.attributes('aria-description')).toBe('Save first');
    expect(plainReason.attributes('aria-description')).toBe('Choose a team');
    expect(label.attributes('aria-description')).toBeUndefined();
  });
});
