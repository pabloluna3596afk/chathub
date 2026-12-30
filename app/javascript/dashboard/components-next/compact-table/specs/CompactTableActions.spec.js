import { mount, flushPromises } from '@vue/test-utils';
import CompactTableActions from '../CompactTableActions.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';

const items = [
  { action: 'delete', label: 'Delete', icon: 'i-lucide-trash-2' },
  { action: 'edit', label: 'Edit', icon: 'i-lucide-pencil' },
  { action: 'duplicate', label: 'Duplicate', icon: 'i-lucide-copy' },
  { action: 'export', label: 'Export', icon: 'i-lucide-download' },
];

describe('CompactTableActions', () => {
  it('keeps the requested row menu when there are only three actions', async () => {
    const wrapper = mount(CompactTableActions, {
      attachTo: document.body,
      props: { items: items.slice(0, 3), label: 'Actions', forceMenu: true },
    });
    expect(wrapper.findAll('button')).toHaveLength(1);
    await wrapper.get('button[aria-haspopup]').trigger('click');
    await flushPromises();
    expect(wrapper.getComponent(DropdownMenu).findAll('button')).toHaveLength(
      3
    );
    wrapper.unmount();
  });

  it.each([1, 2, 3])(
    'uses %s named quick actions, with delete last',
    async count => {
      const wrapper = mount(CompactTableActions, {
        props: { items: items.slice(0, count), label: 'Actions' },
      });
      expect(wrapper.find('[aria-haspopup]').exists()).toBe(false);
      const buttons = wrapper.findAll('button');
      expect(buttons).toHaveLength(count);
      expect(buttons.at(-1).attributes('aria-label')).toBe('Delete');
      expect(buttons.at(-1).classes()).toContain('!text-n-ruby-11');
      await buttons.at(-1).trigger('click');
      expect(wrapper.emitted('action')[0][0].action).toBe('delete');
      wrapper.unmount();
    }
  );

  it.each([1, 2, 3, 4])(
    'uses a menu on mobile with %s allowed actions',
    async count => {
      const wrapper = mount(CompactTableActions, {
        attachTo: document.body,
        props: { items: items.slice(0, count), label: 'Actions', mobile: true },
      });
      expect(wrapper.findComponent(DropdownMenu).exists()).toBe(false);
      await wrapper.get('button').trigger('click');
      await flushPromises();
      const buttons = wrapper.getComponent(DropdownMenu).findAll('button');
      expect(buttons).toHaveLength(count);
      expect(buttons.at(-1).text()).toBe('Delete');
      await buttons.at(-1).trigger('click');
      await flushPromises();
      expect(wrapper.emitted('action')[0][0].action).toBe('delete');
      expect(
        wrapper.get('button[aria-haspopup]').attributes('aria-expanded')
      ).toBe('false');
      wrapper.unmount();
    }
  );

  it('switches from a menu to quick actions when permissions leave three', async () => {
    const wrapper = mount(CompactTableActions, {
      props: { items, label: 'Actions' },
    });
    expect(wrapper.findAll('button')).toHaveLength(1);
    expect(wrapper.get('button').attributes('aria-haspopup')).toBe('dialog');
    await wrapper.setProps({ items: items.slice(0, 3) });
    expect(wrapper.findAll('button')).toHaveLength(3);
    expect(wrapper.find('[aria-haspopup]').exists()).toBe(false);
    wrapper.unmount();
  });
});
