import { shallowMount, flushPromises } from '@vue/test-utils';
import { computed, reactive, ref } from 'vue';
import { createI18n } from 'vue-i18n';
import { createRouter, createMemoryHistory } from 'vue-router';
import roleRoutes from './customRole.routes';
import Index from './Index.vue';
import CustomRoleModal from './component/CustomRoleModal.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import en from 'dashboard/i18n/locale/en/customRole.json';
import es from 'dashboard/i18n/locale/es/customRole.json';

const mocks = vi.hoisted(() => ({ dispatch: vi.fn(), update: vi.fn() }));
let account;
let features;
let getters;
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: mocks.dispatch }),
  useMapGetter: key => computed(() => getters[key]),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: ref(account),
    updateAccount: mocks.update,
    isCloudFeatureEnabled: feature => features[feature],
    accountScopedRoute: name => ({ name }),
  }),
}));
let wrapper;
const render = (component, props = {}, locale = 'en') => {
  wrapper = shallowMount(component, {
    props,
    global: {
      plugins: [createI18n({ legacy: false, locale, messages: { en, es } })],
      stubs: {
        Select,
        Switch,
        Button,
        SettingsLayout: {
          template:
            '<div><slot name="header"/><slot name="body"/><slot/></div>',
        },
      },
      directives: { tooltip: {}, 'overlay-scrollbar': {} },
    },
  });
  return wrapper;
};
beforeEach(() => {
  account = reactive({
    id: 1,
    settings: { agent_contact_visibility: 'all', agent_contact_export: false },
  });
  features = reactive({ custom_roles: false, customer_data_export: true });
  getters = reactive({
    'agents/getAgents': [
      { id: 1, role: 'administrator' },
      { id: 2, role: 'agent' },
      { id: 3, role: 'agent', custom_role_id: 9 },
    ],
    'customRole/getCustomRoles': [
      { id: 9, name: 'Reception', permissions: ['contact_view_inbox'] },
    ],
    'customRole/getUIFlags': { fetchingList: false },
    getCurrentAccountId: 1,
    'accounts/isFeatureEnabledonAccount': (_id, feature) => features[feature],
  });
  mocks.dispatch.mockReset().mockResolvedValue();
  mocks.update.mockReset().mockResolvedValue();
});
afterEach(() => wrapper?.unmount());

it.each(['en', 'es'])(
  'shows basic roles and accurate membership counts without a paid feature (%s)',
  locale => {
    render(Index, {}, locale);
    const rows = wrapper.findComponent(ListTable).props('rows');
    expect(rows.map(row => row.id)).toEqual(['administrator', 'agent']);
    expect(rows.map(row => row.people)).toEqual([1, 1]);
    expect(mocks.dispatch).not.toHaveBeenCalledWith('customRole/getCustomRole');
  }
);
it('adds custom roles to the same list and keeps basics when the plan is lost', async () => {
  features.custom_roles = true;
  render(Index);
  expect(wrapper.findComponent(ListTable).props('rows')).toHaveLength(3);
  expect(mocks.dispatch).toHaveBeenCalledWith('customRole/getCustomRole');
  features.custom_roles = false;
  await flushPromises();
  expect(wrapper.findComponent(ListTable).props('rows')).toHaveLength(2);
});
it('edits agent permissions through account settings without creating a custom role', async () => {
  render(CustomRoleModal, { mode: 'edit', selectedRole: { id: 'agent' } });
  await wrapper.get('select').setValue('inbox');
  await wrapper.get('[role="switch"]').trigger('click');
  await wrapper.get('form').trigger('submit');
  await flushPromises();
  expect(mocks.update).toHaveBeenCalledWith({
    agent_contact_visibility: 'inbox',
    agent_contact_export: true,
  });
  expect(mocks.dispatch).not.toHaveBeenCalled();
  expect(wrapper.emitted('close')).toHaveLength(1);
});
it('disables downloads without a plan and preserves the stored setting', async () => {
  features.customer_data_export = false;
  account.settings.agent_contact_export = true;
  render(CustomRoleModal, { mode: 'edit', selectedRole: { id: 'agent' } });
  expect(wrapper.get('[role="switch"]').attributes('aria-checked')).toBe(
    'false'
  );
  expect(wrapper.get('[role="switch"]').attributes('disabled')).toBeDefined();
  await wrapper.get('form').trigger('submit');
  expect(mocks.update).toHaveBeenCalledWith({
    agent_contact_visibility: 'all',
    agent_contact_export: true,
  });
});
it('preserves legacy contact permissions when only the role name is edited', async () => {
  render(CustomRoleModal, {
    mode: 'edit',
    selectedRole: {
      id: 9,
      name: 'Supervisor',
      description: 'Team',
      permissions: ['contact_manage', 'report_manage'],
    },
  });
  await flushPromises();
  await wrapper.get('input[type="text"]').setValue('Coordinator');
  await wrapper.get('form').trigger('submit');
  expect(mocks.dispatch).toHaveBeenCalledWith('customRole/updateCustomRole', {
    id: 9,
    name: 'Coordinator',
    description: 'Team',
    permissions: ['contact_manage', 'report_manage'],
  });
});
it('replaces legacy permissions only after restricting contact access and explains the effect', async () => {
  render(CustomRoleModal, {
    mode: 'edit',
    selectedRole: {
      id: 9,
      name: 'Supervisor',
      description: 'Team',
      permissions: ['contact_manage', 'report_manage'],
    },
  });
  await flushPromises();
  await wrapper.get('select').setValue('inbox');
  expect(wrapper.find('input[value="contact_manage"]').exists()).toBe(false);
  expect(wrapper.text()).toContain('import or merge');
  await wrapper.get('form').trigger('submit');
  const payload = mocks.dispatch.mock.calls.at(-1)[1];
  expect(payload.permissions).toEqual([
    'report_manage',
    'contact_view_inbox',
    'contact_export',
  ]);
});
it('keeps the editor open when saving fails', async () => {
  mocks.update.mockRejectedValue(new Error('offline'));
  render(CustomRoleModal, { mode: 'edit', selectedRole: { id: 'agent' } });
  await wrapper.get('form').trigger('submit');
  await flushPromises();
  expect(wrapper.emitted('close')).toBeUndefined();
  expect(
    wrapper.find('button[type="submit"]').attributes('disabled')
  ).toBeUndefined();
});

it('loads custom roles when the account response enables the feature after mounting', async () => {
  render(Index);
  expect(mocks.dispatch).not.toHaveBeenCalledWith('customRole/getCustomRole');
  features.custom_roles = true;
  await flushPromises();
  expect(mocks.dispatch).toHaveBeenCalledWith('customRole/getCustomRole');
  expect(wrapper.findComponent(ListTable).props('rows')).toHaveLength(3);
});

it('resolves the new settings URL and saved links to the same administrator screen', () => {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: roleRoutes.routes,
  });
  ['roles-permissions', 'custom-roles'].forEach(segment => {
    const resolved = router.resolve(`/app/accounts/1/settings/${segment}/list`);
    expect(resolved.name).toBe('custom_roles_list');
    expect(resolved.meta.permissions).toEqual(['administrator']);
    expect(resolved.meta.featureFlag).toBeUndefined();
    expect(resolved.meta.installationTypes).toBeUndefined();
  });
  expect(
    router.resolve({ name: 'custom_roles_list', params: { accountId: 1 } }).path
  ).toBe('/app/accounts/1/settings/roles-permissions/list');
});

it('rejects clearing the last effective permission of a contact-only role', async () => {
  render(CustomRoleModal, {
    mode: 'edit',
    selectedRole: {
      id: 9,
      name: 'Reception',
      description: 'Inbox team',
      permissions: ['contact_view_inbox'],
    },
  });
  await flushPromises();
  await wrapper.get('select').setValue('none');
  expect(
    wrapper.get('button[type="submit"]').attributes('disabled')
  ).toBeDefined();
  await wrapper.get('form').trigger('submit');
  expect(mocks.dispatch).not.toHaveBeenCalled();
});
