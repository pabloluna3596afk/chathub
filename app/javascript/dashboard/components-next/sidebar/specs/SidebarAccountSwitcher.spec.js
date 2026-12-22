import { mount } from '@vue/test-utils';
import { computed, ref } from 'vue';
import { createI18n } from 'vue-i18n';
import es from 'dashboard/i18n/locale/es/agentMgmt.json';
import SidebarAccountSwitcher from '../SidebarAccountSwitcher.vue';

const membership = ref({
  id: 1,
  name: 'Clínica del Río',
  role: 'administrator',
});
const otherAccounts = ref([]);
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: ref(1), currentAccount: membership }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => {
    if (key === 'getCurrentUser')
      return computed(() => ({
        accounts: [membership.value, ...otherAccounts.value],
      }));
    if (key === 'getUserAccounts')
      return computed(() => [membership.value, ...otherAccounts.value]);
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
          DropdownItem: {
            name: 'DropdownItem',
            props: ['click'],
            template: '<button @click="click"><slot name="label"/></button>',
          },
          Logo: { template: '<svg/>' },
        },
      },
    });

  beforeEach(() => {
    otherAccounts.value = [];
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

  it('keeps long organization and custom role names complete beside the logo and account chevron', () => {
    membership.value = {
      ...membership.value,
      name: 'Centro de Especialidades Médicas del Pacífico',
      role: 'agent',
      custom_role_id: 7,
      custom_role: {
        name: 'Coordinación de Atención y Seguimiento de Pacientes',
      },
    };
    otherAccounts.value = [
      { id: 2, name: 'Clínica del Río', role: 'administrator' },
    ];
    const wrapper = render();
    expect(wrapper.get('#account-2').element.tagName).toBe('BUTTON');
    expect(
      typeof wrapper
        .findAllComponents({ name: 'DropdownItem' })[0]
        .props('click')
    ).toBe('function');
    const header = wrapper.get('#sidebar-account-switcher');

    expect(header.text()).toContain(membership.value.name);
    expect(header.text()).toContain(membership.value.custom_role.name);
    expect(header.find('.truncate').exists()).toBe(false);
    expect(header.find('svg.size-5').exists()).toBe(true);
    expect(header.find('.i-lucide-chevron-down').exists()).toBe(true);
    expect(header.classes()).toContain('items-start');
    expect(header.attributes('aria-expanded')).toBe('false');
  });
});
