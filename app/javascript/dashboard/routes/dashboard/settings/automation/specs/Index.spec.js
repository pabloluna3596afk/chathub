import { shallowMount } from '@vue/test-utils';
import { vi } from 'vitest';
import Index from '../Index.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';

const { accountState, dispatch, routerPush } = vi.hoisted(() => ({
  accountState: {
    features: {},
    isCloud: true,
    userType: 'User',
  },
  dispatch: vi.fn().mockResolvedValue([]),
  routerPush: vi.fn(),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRouter: () => ({ push: routerPush }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStoreGetters: () => ({
    getCurrentAccountId: { value: 1 },
    'accounts/isFeatureEnabledonAccount': {
      value: (_accountId, flag) => Boolean(accountState.features[flag]),
    },
    'automations/getAutomations': { value: [] },
    'automations/getUIFlags': { value: { isFetching: false } },
  }),
  useStore: () => ({ dispatch }),
  useMapGetter: key => {
    if (key === 'accounts/getUIFlags') return { value: {} };
    return { value: { id: 7, type: accountState.userType } };
  },
}));
vi.mock('dashboard/composables/usePolicy', () => ({
  usePolicy: () => ({
    checkInstallationType: () => accountState.isCloud,
  }),
}));

const mountIndex = () =>
  shallowMount(Index, {
    global: {
      renderStubDefaultSlot: true,
      mocks: { $t: key => key },
      stubs: {
        EmptyStateLayout: {
          name: 'EmptyStateLayout',
          props: ['title', 'subtitle'],
          template:
            '<section><h2>{{ title }}</h2><p>{{ subtitle }}</p><slot name="empty-state-item"/><slot name="actions"/></section>',
        },
        Button: {
          name: 'Button',
          props: ['label'],
          template: '<button @click="$emit(\'click\')">{{ label }}</button>',
        },
        'woot-delete-modal': true,
        'woot-confirm-modal': true,
        SettingsLayout: {
          name: 'SettingsLayout',
          template:
            '<div><slot name="header"/><slot name="body"/><slot/></div>',
        },
      },
    },
  });

describe('Automations plan access', () => {
  beforeEach(() => {
    sessionStorage.clear();
    accountState.features = {};
    accountState.isCloud = true;
    accountState.userType = 'User';
    dispatch.mockClear();
    routerPush.mockClear();
  });

  it('returns to the selected time queue after leaving the list', async () => {
    accountState.features.delayed_automations = true;
    let wrapper = mountIndex();
    const eventTabs = wrapper
      .findAllComponents(TabBar)
      .find(bar => bar.props('tabs').some(tab => tab.key === 'time'));
    await eventTabs.vm.$emit('tabChanged', { key: 'time' });
    wrapper.unmount();
    wrapper = mountIndex();
    expect(
      wrapper
        .findAllComponents(TabBar)
        .find(bar => bar.props('tabs').some(tab => tab.key === 'time'))
        .props('initialActiveTab')
    ).toBe(1);
    wrapper.unmount();
  });

  it('shows the upgrade preamble and billing action when plan flags are missing', async () => {
    const wrapper = mountIndex();

    expect(wrapper.findComponent({ name: 'EmptyStateLayout' }).exists()).toBe(
      true
    );
    expect(wrapper.text()).toContain(
      'SIDEBAR.UPGRADE_PREVIEW.AUTOMATIONS.TITLE'
    );
    expect(wrapper.text()).toContain('SIDEBAR.UPGRADE_PREVIEW.UNLOCK');
    expect(dispatch).not.toHaveBeenCalledWith('automations/get');

    await wrapper.get('button').trigger('click');
    expect(routerPush).toHaveBeenCalledWith({
      name: 'billing_settings_index',
      params: { accountId: 1 },
    });
    wrapper.unmount();
  });

  it('keeps automation available when either mapped plan flag is enabled', () => {
    accountState.features.delayed_automations = true;
    const wrapper = mountIndex();

    expect(wrapper.findComponent({ name: 'EmptyStateLayout' }).exists()).toBe(
      false
    );
    expect(wrapper.findComponent({ name: 'SettingsLayout' }).exists()).toBe(
      true
    );
    expect(dispatch).toHaveBeenCalledWith('automations/get');
    wrapper.unmount();
  });

  it('does not show the upgrade preamble on self-hosted installations', () => {
    accountState.isCloud = false;
    const wrapper = mountIndex();

    expect(wrapper.findComponent({ name: 'EmptyStateLayout' }).exists()).toBe(
      false
    );
    wrapper.unmount();
  });

  it('does not show the upgrade preamble to Super Admin users', () => {
    accountState.userType = 'SuperAdmin';
    const wrapper = mountIndex();

    expect(wrapper.findComponent({ name: 'EmptyStateLayout' }).exists()).toBe(
      false
    );
    wrapper.unmount();
  });
});
