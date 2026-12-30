import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import { createStore } from 'vuex';
import SidebarProfileMenuStatus from '../SidebarProfileMenuStatus.vue';
import DropdownContainer from '../../dropdown-menu/base/DropdownContainer.vue';
import { useAlert } from 'dashboard/composables';
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useImpersonation', () => ({
  useImpersonation: () => ({ isImpersonating: ref(false) }),
}));

it('MENU-02 renders native state buttons and dispatches the selected availability without closing the profile', async () => {
  const updateAvailability = vi.fn().mockResolvedValue(true);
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
    await flushPromises();
    const options = Array.from(
      document.querySelectorAll('[data-menu-popover] button')
    );
    expect(options).toHaveLength(3);
    expect(options.every(item => item.tagName === 'BUTTON')).toBe(true);
    options[1].focus();
    options[1].click();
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

it('AV-05 reports a failed availability update and preserves the restored status', async () => {
  const updateAvailability = vi.fn().mockResolvedValue(false);
  const store = createStore({
    getters: {
      getCurrentUserAvailability: () => 'online',
      getCurrentAccountId: () => 1,
      getCurrentUserAutoOffline: () => false,
    },
    actions: { updateAvailability },
  });
  const wrapper = mount(SidebarProfileMenuStatus, {
    attachTo: document.body,
    global: { plugins: [store] },
  });
  try {
    await wrapper.get('button').trigger('click');
    await flushPromises();
    document.querySelectorAll('[data-menu-popover] button')[1].click();
    await flushPromises();
    expect(updateAvailability).toHaveBeenCalledWith(expect.anything(), {
      availability: 'busy',
      account_id: 1,
    });
    expect(useAlert).toHaveBeenCalledWith(
      'PROFILE_SETTINGS.FORM.AVAILABILITY.SET_AVAILABILITY_ERROR'
    );
    expect(wrapper.get('[aria-haspopup="menu"]').text()).toContain(
      'PROFILE_SETTINGS.FORM.AVAILABILITY.STATUS.ONLINE'
    );
  } finally {
    wrapper.unmount();
  }
});
