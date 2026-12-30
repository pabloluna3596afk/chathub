import { mount, flushPromises } from '@vue/test-utils';
import ContactSortMenu from '../ContactSortMenu.vue';
import CompanySortMenu from 'dashboard/components-next/Companies/CompaniesHeader/components/CompanySortMenu.vue';
import SelectMenu from 'dashboard/components-next/selectmenu/SelectMenu.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));

describe('ContactSortMenu', () => {
  it.each([ContactSortMenu, CompanySortMenu])(
    'closes with Escape and restores the trigger focus',
    async component => {
      const wrapper = mount(component, { attachTo: document.body });
      const trigger = wrapper.get('button');
      await trigger.trigger('click');
      wrapper.findAll('button')[1].element.focus();
      window.dispatchEvent(
        new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })
      );
      await flushPromises();
      expect(trigger.attributes('aria-expanded')).toBe('false');
      expect(document.activeElement).toBe(trigger.element);
      wrapper.unmount();
    }
  );

  it('uses the upstream anchored menu and keeps the panel inside the mobile edge', async () => {
    const wrapper = mount(ContactSortMenu, {
      props: { activeSort: 'last_activity_at', activeOrdering: '' },
      global: { mocks: { $t: key => key } },
    });

    await wrapper.get('button').trigger('click');

    const panel = wrapper.get('.absolute.top-full');
    expect(panel.classes()).toContain('ltr:right-0');
    expect(panel.classes()).toContain('w-72');
    expect(wrapper.findAllComponents(SelectMenu)).toHaveLength(2);
    expect(wrapper.html()).not.toContain('dialog');
  });
});
