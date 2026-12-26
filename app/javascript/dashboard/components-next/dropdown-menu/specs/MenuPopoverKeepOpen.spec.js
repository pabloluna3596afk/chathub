import { mount, flushPromises } from '@vue/test-utils';
import MenuPopover from '../MenuPopover.vue';
import DropdownMenu from '../DropdownMenu.vue';

const render = props =>
  mount(MenuPopover, {
    attachTo: document.body,
    props: { open: true, menuItems: [{ label: 'One', value: 1 }], ...props },
    slots: { trigger: '<button>Open</button>' },
  });

describe('MenuPopover options for marking several values', () => {
  it('closes after choosing and leaves Tab alone by default', async () => {
    const wrapper = render();
    const menu = wrapper.getComponent(DropdownMenu);
    expect(menu.get('button').attributes('role')).toBeUndefined();
    expect(menu.get('button').attributes('aria-checked')).toBeUndefined();
    await menu.get('button').trigger('keydown', { key: 'Tab' });
    expect(wrapper.emitted('update:open')).toBeUndefined();
    await menu.get('button').trigger('click');
    await flushPromises();
    expect(wrapper.emitted('update:open')).toEqual([[false]]);
    wrapper.unmount();
  });

  it('stays open when asked to', async () => {
    const wrapper = render({ closeOnSelect: false });
    const menu = wrapper.getComponent(DropdownMenu);
    await menu.get('button').trigger('click');
    await flushPromises();
    expect(wrapper.emitted('action')).toHaveLength(1);
    expect(wrapper.emitted('update:open')).toBeUndefined();
    await menu.get('button').trigger('keydown', { key: 'Escape' });
    expect(wrapper.emitted('update:open')).toEqual([[false]]);
    wrapper.unmount();
  });
});
