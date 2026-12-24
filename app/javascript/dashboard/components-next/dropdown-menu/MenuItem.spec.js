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
    const description = item =>
      item.get('button').attributes('aria-description');
    expect(description(reason)).toBe('Save first');
    expect(description(plainReason)).toBe('Choose a team');
    expect(description(label)).toBeUndefined();
  });

  it('shows the reason on hover from an element the disabled button does not block', () => {
    let host;
    const wrapper = mount(MenuItem, {
      props: { chatMenu: true, title: 'Save first', disabled: true },
      attrs: { 'data-testid': 'blocked' },
      slots: { default: '<span>Resolve</span>' },
      global: {
        directives: {
          tooltip: el => {
            host = el;
          },
        },
      },
    });
    const button = wrapper.get('button[data-testid="blocked"]');

    expect(button.attributes('disabled')).toBeDefined();
    expect(host.matches(':disabled')).toBe(false);
    expect(host.contains(button.element)).toBe(true);
    expect(host.classList.contains('pointer-events-none')).toBe(false);
  });
});
