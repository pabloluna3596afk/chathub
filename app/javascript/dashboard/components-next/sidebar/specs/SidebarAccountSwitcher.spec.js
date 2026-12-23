import { mount } from '@vue/test-utils';
import { computed, ref, nextTick } from 'vue';
import { createI18n } from 'vue-i18n';
import es from 'dashboard/i18n/locale/es/agentMgmt.json';
import SidebarAccountSwitcher from '../SidebarAccountSwitcher.vue';
const membership = ref({
  id: 1,
  name: 'Clínica del Río',
  role: 'administrator',
});
const otherAccounts = ref([]);
const config = ref({});
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: ref(1), currentAccount: membership }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key =>
    key === 'getCurrentUser'
      ? computed(() => ({
          accounts: [membership.value, ...otherAccounts.value],
        }))
      : config,
}));
const render = props =>
  mount(SidebarAccountSwitcher, {
    props,
    attachTo: document.body,
    global: {
      plugins: [createI18n({ legacy: false, locale: 'es', messages: { es } })],
      stubs: {
        TeleportWithDirection: { template: '<div><slot/></div>' },
        Logo: { template: '<svg/>' },
      },
    },
  });
describe('Sidebar organizations', () => {
  let wrapper;
  beforeEach(() => {
    otherAccounts.value = [];
    config.value = {};
    membership.value = {
      id: 1,
      name: 'Clínica del Río',
      role: 'administrator',
    };
  });
  afterEach(() => wrapper.unmount());
  it('keeps a single organization without creation closed', async () => {
    wrapper = render();
    const trigger = wrapper.get('#sidebar-account-switcher');
    await trigger.trigger('click');
    expect(trigger.text()).toContain('Administrador');
    expect(trigger.attributes('aria-haspopup')).toBeUndefined();
    expect(wrapper.find('[role="menu"]').exists()).toBe(false);
  });
  it('offers creation even with one organization', async () => {
    config.value = { createNewAccountFromDashboard: true };
    wrapper = render();
    await wrapper.get('#sidebar-account-switcher').trigger('click');
    const items = wrapper.findAll('[role="menuitem"]');
    expect(items).toHaveLength(2);
    await items[1].trigger('click');
    expect(wrapper.emitted('showCreateAccountModal')).toHaveLength(1);
  });
  it('shows custom roles in the header and another membership', async () => {
    membership.value = {
      ...membership.value,
      custom_role_id: 7,
      custom_role: { name: 'Coordinación de pacientes' },
    };
    otherAccounts.value = [{ id: 2, name: 'Casa Oliva', role: 'agent' }];
    wrapper = render();
    await wrapper.get('#sidebar-account-switcher').trigger('click');
    expect(wrapper.get('#sidebar-account-switcher').text()).toContain(
      'Coordinación de pacientes'
    );
    expect(wrapper.get('#account-2').text()).toContain('Agente');
    expect(wrapper.get('#account-1').attributes('aria-current')).toBe('true');
  });
  it('supports arrows, Home, End and Escape with focus returned to the trigger', async () => {
    otherAccounts.value = [{ id: 2, name: 'Casa Oliva', role: 'agent' }];
    wrapper = render();
    const trigger = wrapper.get('#sidebar-account-switcher');
    await trigger.trigger('keydown', { key: 'ArrowDown' });
    await nextTick();
    expect(document.activeElement.id).toBe('account-2');
    document.activeElement.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'ArrowDown', bubbles: true })
    );
    expect(document.activeElement.id).toBe('account-1');
    document.activeElement.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Home', bubbles: true })
    );
    expect(document.activeElement.id).toBe('account-2');
    document.activeElement.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'End', bubbles: true })
    );
    expect(document.activeElement.id).toBe('account-1');
    document.activeElement.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })
    );
    await nextTick();
    expect(wrapper.find('[role="menu"]').exists()).toBe(false);
    expect(document.activeElement).toBe(trigger.element);
  });
  it('opens from the collapsed logo with the same choices', async () => {
    otherAccounts.value = [{ id: 2, name: 'Casa Oliva', role: 'agent' }];
    wrapper = render({ isCollapsed: true });
    await wrapper.get('#sidebar-account-switcher').trigger('click');
    expect(wrapper.findAll('[role="menuitem"]')).toHaveLength(2);
    expect(
      wrapper.get('#sidebar-account-switcher').attributes('aria-label')
    ).toBe('Clínica del Río');
  });
});
