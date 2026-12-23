import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import SidebarSortMenu from '../SidebarSortMenu.vue';
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/useDropdownPosition', () => ({
  useDropdownPosition: () => ({
    fixedPosition: ref({ class: 'fixed', style: {} }),
    updatePosition: vi.fn(),
  }),
}));
describe('sidebar sorting keyboard', () => {
  it('closes on Escape and returns focus to its own trigger', async () => {
    const wrapper = mount(SidebarSortMenu, {
      attachTo: document.body,
      global: {
        stubs: {
          Button: { template: '<button><slot/></button>' },
          TeleportWithDirection: { template: '<div><slot/></div>' },
          DropdownMenu: {
            template: '<div data-sort-content>Sort choices</div>',
          },
        },
      },
    });
    const trigger = wrapper.get('button');
    trigger.element.focus();
    await trigger.trigger('click');
    expect(wrapper.find('[data-sort-content]').exists()).toBe(true);
    trigger.element.dispatchEvent(
      new KeyboardEvent('keydown', {
        key: 'Escape',
        bubbles: true,
        cancelable: true,
      })
    );
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-sort-content]').exists()).toBe(false);
    expect(document.activeElement).toBe(trigger.element);
    expect(wrapper.emitted('toggle').at(-1)).toEqual([false]);
    wrapper.unmount();
  });
});
