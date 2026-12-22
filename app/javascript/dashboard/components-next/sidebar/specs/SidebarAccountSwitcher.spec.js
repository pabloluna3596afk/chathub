import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import { createI18n } from 'vue-i18n';
import es from 'dashboard/i18n/locale/es/agentMgmt.json';
import SidebarAccountSwitcher from '../SidebarAccountSwitcher.vue';

const membership = ref({
  id: 1,
  name: 'Clínica del Río',
  role: 'administrator',
});
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: ref(1), currentAccount: membership }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => {
    if (key === 'getCurrentUser') return ref({ accounts: [membership.value] });
    if (key === 'getUserAccounts') return ref([membership.value]);
    return ref({});
  },
}));

describe('Sidebar account membership', () => {
  const render = (props = {}) =>
    mount(SidebarAccountSwitcher, {
      props,
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'es', messages: { es } }),
        ],
        stubs: {
          DropdownContainer: {
            template:
              '<div><slot name="trigger" :toggle="() => {}" :is-open="false"/><slot/></div>',
          },
          DropdownBody: { template: '<div><slot/></div>' },
          DropdownSection: { template: '<div><slot/></div>' },
          DropdownItem: { template: '<div><slot name="label"/></div>' },
          Logo: { template: '<svg/>' },
        },
      },
    });

  beforeEach(() => {
    membership.value = {
      id: 1,
      name: 'Clínica del Río',
      role: 'administrator',
    };
  });

  it('shows the organization above the translated administrator role', () => {
    const wrapper = render();
    expect(wrapper.get('#sidebar-account-switcher .text-sm').text()).toBe(
      'Clínica del Río'
    );
    expect(wrapper.get('#sidebar-account-switcher .text-xs').text()).toBe(
      'Administrador'
    );
    expect(wrapper.text()).not.toContain('administrator');
  });

  it('translates agent in the trigger and dropdown', () => {
    membership.value.role = 'agent';
    const wrapper = render({ isCollapsed: true });
    expect(wrapper.text()).toContain('Agente');
    expect(wrapper.text()).not.toContain('agent');
  });

  it('shows the configured custom role name', () => {
    membership.value = {
      ...membership.value,
      role: 'agent',
      custom_role_id: 7,
      custom_role: { name: 'Coordinación' },
    };
    expect(render().get('#sidebar-account-switcher').text()).toContain(
      'Coordinación'
    );
  });

  it('preserves the collapsed logo trigger dimensions', () => {
    const wrapper = render({ isCollapsed: true });
    expect(wrapper.get('button').classes()).toContain('p-2');
    expect(wrapper.get('svg').classes()).toContain('size-7');
    expect(wrapper.find('#sidebar-account-switcher').exists()).toBe(false);
  });
});
