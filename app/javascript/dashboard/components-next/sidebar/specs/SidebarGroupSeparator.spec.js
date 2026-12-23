import { mount } from '@vue/test-utils';
import SidebarGroupSeparator from '../SidebarGroupSeparator.vue';

describe('sidebar section sorting availability', () => {
  it('removes sorting from the keyboard path while folded, and restores it when opened', async () => {
    const wrapper = mount(SidebarGroupSeparator, {
      props: {
        label: 'Teams',
        collapsible: true,
        isExpanded: false,
        sortOptions: ['alphabetical_asc'],
      },
      global: {
        stubs: {
          SidebarSortMenu: {
            template: '<button aria-label="Sort">Sort</button>',
          },
        },
      },
    });
    expect(wrapper.find('[aria-label="Sort"]').exists()).toBe(false);
    await wrapper.get('button').trigger('click');
    expect(wrapper.emitted('toggle')).toHaveLength(1);
    await wrapper.setProps({ isExpanded: true });
    expect(wrapper.get('[aria-label="Sort"]').isVisible()).toBe(true);
    await wrapper.setProps({ isExpanded: false });
    expect(wrapper.find('[aria-label="Sort"]').exists()).toBe(false);
    wrapper.unmount();
  });
});
