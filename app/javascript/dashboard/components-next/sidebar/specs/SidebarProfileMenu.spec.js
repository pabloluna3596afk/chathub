import { mount, flushPromises, DOMWrapper } from '@vue/test-utils';
import { createStore } from 'vuex';
import SidebarProfileMenu from '../SidebarProfileMenu.vue';
import DropdownContainer from '../../dropdown-menu/base/DropdownContainer.vue';

describe('SidebarProfileMenu help center', () => {
  let wrapper;
  const helpCenterURL = 'https://help.example.com/hc/help-center/es_EC';

  afterEach(() => wrapper?.unmount());

  it.each([
    { branded: false, collapsed: false },
    { branded: true, collapsed: false },
    { branded: false, collapsed: true },
    { branded: true, collapsed: true },
  ])(
    'opens the help center in a new tab (%o)',
    async ({ branded, collapsed }) => {
      const store = createStore({
        getters: {
          getCurrentUser: () => ({
            available_name: 'Agent',
            email: 'agent@test.com',
          }),
          getCurrentUserAvailability: () => 'online',
          getUISettings: () => ({}),
          getCurrentAccountId: () => 1,
          'accounts/isFeatureEnabledonAccount': () => () => false,
          'globalConfig/get': () => ({ helpCenterURL }),
          'globalConfig/isACustomBrandedInstance': () => branded,
        },
      });
      wrapper = mount(SidebarProfileMenu, {
        props: { isCollapsed: collapsed },
        global: {
          plugins: [store],
          stubs: {
            SidebarProfileMenuStatus: true,
            Avatar: true,
            RouterLink: true,
          },
        },
      });

      await wrapper.get('button').trigger('click');
      const menu = collapsed ? new DOMWrapper(document.body) : wrapper;
      const link = menu.get(`a[href="${helpCenterURL}"]`);
      expect(link.text()).toBe('SIDEBAR_ITEMS.HELP_CENTER');
      expect(link.attributes('target')).toBe('_blank');
      expect(menu.text().includes('SIDEBAR_ITEMS.DOCS')).toBe(!branded);
      expect(menu.text().includes('SIDEBAR_ITEMS.CHANGELOG')).toBe(!branded);
    }
  );

  it.each([undefined, null, ''])('hides help without a URL (%s)', async url => {
    const store = createStore({
      getters: {
        getCurrentUser: () => ({
          available_name: 'Agent',
          email: 'agent@test.com',
        }),
        getCurrentUserAvailability: () => 'online',
        getUISettings: () => ({}),
        getCurrentAccountId: () => 1,
        'accounts/isFeatureEnabledonAccount': () => () => false,
        'globalConfig/get': () => ({ helpCenterURL: url }),
        'globalConfig/isACustomBrandedInstance': () => true,
      },
    });
    wrapper = mount(SidebarProfileMenu, {
      global: {
        plugins: [store],
        stubs: {
          SidebarProfileMenuStatus: true,
          Avatar: true,
          RouterLink: true,
        },
      },
    });

    await wrapper.get('button').trigger('click');
    expect(wrapper.text()).not.toContain('SIDEBAR_ITEMS.HELP_CENTER');
  });
});

it('MENU-03 exposes its popup state and closes on Escape with focus restored', async () => {
  const store = createStore({
    getters: {
      getCurrentUser: () => ({
        available_name: 'Agent',
        email: 'agent@test.com',
      }),
      getCurrentUserAvailability: () => 'online',
      getUISettings: () => ({}),
      getCurrentAccountId: () => 1,
      'accounts/isFeatureEnabledonAccount': () => () => false,
      'globalConfig/get': () => ({}),
      'globalConfig/isACustomBrandedInstance': () => true,
    },
  });
  const wrapper = mount(SidebarProfileMenu, {
    attachTo: document.body,
    global: {
      plugins: [store],
      stubs: { SidebarProfileMenuStatus: true, Avatar: true, RouterLink: true },
    },
  });
  try {
    const trigger = wrapper.get('button');
    trigger.element.focus();
    await trigger.trigger('click');
    expect(trigger.attributes('aria-expanded')).toBe('true');
    expect(trigger.attributes('aria-haspopup')).toBe('menu');
    await trigger.trigger('keydown', { key: 'Escape' });
    await flushPromises();
    expect(trigger.attributes('aria-expanded')).toBe('false');
    expect(document.activeElement).toBe(trigger.element);
  } finally {
    wrapper.unmount();
  }
});

it('AV-04 anchors the collapsed profile beside the sidebar and keeps expanded placement', async () => {
  const store = createStore({
    getters: {
      getCurrentUser: () => ({
        available_name: 'Agent',
        email: 'agent@test.com',
      }),
      getCurrentUserAvailability: () => 'online',
      getUISettings: () => ({}),
      getCurrentAccountId: () => 1,
      'accounts/isFeatureEnabledonAccount': () => () => false,
      'globalConfig/get': () => ({}),
      'globalConfig/isACustomBrandedInstance': () => true,
    },
  });
  const wrapper = mount(SidebarProfileMenu, {
    props: { isCollapsed: true },
    attachTo: document.body,
    global: {
      plugins: [store],
      stubs: { SidebarProfileMenuStatus: true, Avatar: true, RouterLink: true },
    },
  });
  try {
    await wrapper.get('button').trigger('click');
    const panel = () =>
      document.querySelector('.n-dropdown-body').parentElement;
    expect(
      wrapper.getComponent(DropdownContainer).props('positionOptions')
    ).toMatchObject({ side: 'inline-end', inlineAlign: 'end' });
    expect(
      wrapper.getComponent(DropdownContainer).props('positionAnchor')
    ).toBeTypeOf('function');
    expect(document.body.textContent).toContain(
      'SIDEBAR_ITEMS.KEYBOARD_SHORTCUTS'
    );
    expect(document.body.textContent).toContain('SIDEBAR_ITEMS.LOGOUT');
    await wrapper.setProps({ isCollapsed: false });
    await wrapper.get('button').trigger('click');
    expect(panel().classList.contains('bottom-12')).toBe(true);
    expect(
      wrapper.getComponent(DropdownContainer).props('positionAnchor')
    ).toBeNull();
    await wrapper.setProps({ isSidebarVisible: false });
    expect(wrapper.find('.n-dropdown-body').exists()).toBe(false);
  } finally {
    wrapper.unmount();
  }
});
