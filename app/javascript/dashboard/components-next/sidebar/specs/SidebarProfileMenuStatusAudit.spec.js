import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import { createStore } from 'vuex';
import SidebarProfileMenuStatus from '../SidebarProfileMenuStatus.vue';
import DropdownContainer from '../../dropdown-menu/base/DropdownContainer.vue';
import DropdownItem from '../../dropdown-menu/base/DropdownItem.vue';
vi.mock('dashboard/composables/useImpersonation', () => ({
  useImpersonation: () => ({ isImpersonating: ref(false) }),
}));

it('MENU-02 renders native state buttons and dispatches the selected availability without closing the profile', async () => {
  const updateAvailability = vi.fn();
  const store = createStore({
    getters: {
      getCurrentUserAvailability: () => 'online',
      getCurrentAccountId: () => 1,
      getCurrentUserAutoOffline: () => false,
    },
    actions: { updateAvailability },
  });
  const wrapper = mount(
    {
      components: { DropdownContainer, SidebarProfileMenuStatus },
      template: `<DropdownContainer><template #trigger="{toggle}"><button @click="toggle">Profile</button></template><SidebarProfileMenuStatus /></DropdownContainer>`,
    },
    { attachTo: document.body, global: { plugins: [store] } }
  );
  try {
    await wrapper.get('button').trigger('click');
    const status = wrapper.getComponent(SidebarProfileMenuStatus);
    const trigger = status.get('button');
    await trigger.trigger('click');
    const options = status
      .findAllComponents(DropdownItem)
      .filter(item => item.props('label'));
    expect(options).toHaveLength(3);
    expect(options.every(item => item.find('button').exists())).toBe(true);
    options[1].get('button').element.focus();
    await options[1].get('button').trigger('click');
    await flushPromises();
    expect(document.activeElement).toBe(trigger.element);
    expect(updateAvailability).toHaveBeenCalledWith(expect.anything(), {
      availability: 'busy',
      account_id: 1,
    });
    expect(wrapper.findComponent(SidebarProfileMenuStatus).exists()).toBe(true);
  } finally {
    wrapper.unmount();
  }
});
