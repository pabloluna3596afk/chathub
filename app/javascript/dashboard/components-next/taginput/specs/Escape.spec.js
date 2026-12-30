import { mount } from '@vue/test-utils';
import TagInput from '../TagInput.vue';
import InlineInput from '../../inline-input/InlineInput.vue';

it('keeps existing InlineInput Escape handling by default', async () => {
  const wrapper = mount(InlineInput);
  const event = new KeyboardEvent('keydown', {
    key: 'Escape',
    bubbles: true,
    cancelable: true,
  });
  wrapper.get('input').element.dispatchEvent(event);
  expect(event.defaultPrevented).toBe(true);
  expect(wrapper.emitted('escapePress')).toHaveLength(1);
  wrapper.unmount();
});

it.each([false, true])(
  'consumes Escape only for an open suggestions list (%s)',
  async showDropdown => {
    const wrapper = mount(TagInput, {
      props: {
        showDropdown,
        menuItems: [{ action: 'select', value: 'one', label: 'One' }],
      },
    });
    const outer = vi.fn();
    wrapper.element.addEventListener('keydown', outer);
    const event = new KeyboardEvent('keydown', {
      key: 'Escape',
      bubbles: true,
      cancelable: true,
    });
    wrapper.get('input').element.dispatchEvent(event);
    await wrapper.vm.$nextTick();
    expect(event.defaultPrevented).toBe(showDropdown);
    expect(outer).toHaveBeenCalledTimes(showDropdown ? 0 : 1);
    expect(wrapper.findComponent({ name: 'DropdownMenu' }).exists()).toBe(
      false
    );
    const second = new KeyboardEvent('keydown', {
      key: 'Escape',
      bubbles: true,
      cancelable: true,
    });
    wrapper.get('input').element.dispatchEvent(second);
    expect(second.defaultPrevented).toBe(false);
    wrapper.unmount();
  }
);
