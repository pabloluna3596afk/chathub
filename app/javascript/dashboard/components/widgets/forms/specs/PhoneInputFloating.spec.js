import { mount, flushPromises } from '@vue/test-utils';
import PhoneInput from '../PhoneInput.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';

describe('PhoneInput floating country selector', () => {
  it('escapes a clipped parent, preserves country events and returns focus to the number', async () => {
    const parent = document.createElement('div');
    parent.style.overflow = 'hidden';
    document.body.append(parent);
    const wrapper = mount(PhoneInput, { attachTo: parent });
    try {
      await wrapper.get('button').trigger('click');
      await flushPromises();
      const menu = wrapper.getComponent(DropdownMenu);
      expect(menu.element.parentElement).toBe(document.body);
      await menu
        .findAll('button')
        .find(button => button.text().includes('Ecuador'))
        .trigger('click');
      await flushPromises();
      expect(wrapper.emitted('setCode').at(-1)).toEqual(['+593']);
      expect(wrapper.findComponent(DropdownMenu).exists()).toBe(false);
      expect(document.activeElement).toBe(wrapper.get('input').element);
      await wrapper.get('input').setValue('991234567');
      expect(wrapper.emitted('update:modelValue').at(-1)).toEqual([
        '991234567',
      ]);
      await wrapper.get('button').trigger('click');
      await flushPromises();
      const clear = wrapper.getComponent(MenuPopover).props('menuItems')[0];
      wrapper.getComponent(DropdownMenu).vm.$emit('action', clear);
      await flushPromises();
      expect(wrapper.emitted('setCode').at(-1)).toEqual(['']);
    } finally {
      wrapper.unmount();
      parent.remove();
    }
  });
});
