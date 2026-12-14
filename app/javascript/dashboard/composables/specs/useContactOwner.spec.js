import { computed, ref, reactive } from 'vue';
import { mount, flushPromises, enableAutoUnmount } from '@vue/test-utils';
import {
  useContactOwner,
  hasContactOwnerFilter,
  isContactOwnerVariable,
} from '../useContactOwner';
import { resolveVisibleColumns } from 'dashboard/helper/contactTableColumns';
import Settings from 'dashboard/routes/dashboard/settings/assignmentPolicy/components/ContactOwnerSettings.vue';
import Selector from 'dashboard/components-next/Contacts/ContactAssigneeSelector.vue';
import FlowFooter from 'dashboard/routes/dashboard/settings/flows/FlowFooter.vue';
import Reservation from 'dashboard/components/widgets/conversation/ContactOwnerReservationBanner.vue';
import { useSystemVariables } from 'dashboard/components-next/whatsapp/send-center/useSystemVariables';

import ContactColumnMenu from 'dashboard/components-next/Contacts/ContactsHeader/components/ContactColumnMenu.vue';
import ContactExportDialog from 'dashboard/components-next/Contacts/ContactsForm/ContactExportDialog.vue';
import ContactsTable from 'dashboard/components-next/Contacts/ContactsTable/ContactsTable.vue';
import ContactsFilter from 'dashboard/components-next/filter/ContactsFilter.vue';
import PanelWidgetCard from 'dashboard/routes/dashboard/settings/reports/panels/components/PanelWidgetCard.vue';
import { useVariableCatalog } from '../useVariableCatalog';
enableAutoUnmount(afterEach);

const mocks = vi.hoisted(() => ({
  update: vi.fn(),
  dispatch: vi.fn(),
  plans: vi.fn(),
  preview: vi.fn(),
  catalog: vi.fn(),
  persist: vi.fn(),
}));
const settings = ref({
  contacts_table_columns: ['name', 'assigned_agent', 'email'],
});
const filters = ref([]);
const route = reactive({ params: { accountId: 1 }, query: {} });
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: settings,
    updateUISettings: mocks.persist,
  }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ push: vi.fn() }),
}));
const account = ref({});
const admin = ref(true);
const chat = ref({});
const accountId = computed(() => account.value.id);
const getters = { getCurrentUser: { id: 7 }, 'agents/getAgents': [] };
vi.mock('../useAccount', () => ({
  useAccount: () => ({
    currentAccount: account,
    accountId,
    updateAccount: mocks.update,
  }),
}));
vi.mock('../useAdmin', () => ({ useAdmin: () => ({ isAdmin: admin }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/plans', () => ({ default: { get: mocks.plans } }));
vi.mock('dashboard/api/variables', () => ({
  default: { preview: mocks.preview, catalog: mocks.catalog },
}));
vi.mock('vuex', () => ({
  useStore: () => ({ getters, dispatch: mocks.dispatch }),
}));
vi.mock('../store', () => ({
  useStore: () => ({
    dispatch: mocks.dispatch,
    state: { route: { params: { accountId: accountId.value } } },
    getters: { 'accounts/getAccount': () => account.value },
  }),
  useFunctionGetter: () => ref({ id: 1 }),
  useMapGetter: name => {
    if (name === 'getSelectedChat') return chat;
    if (name === 'getCurrentAccountId') return accountId;
    if (name === 'attributes/getAttributesByModel') return ref(() => []);
    if (
      name === 'attributes/getContactAttributes' ||
      name === 'labels/getLabels'
    )
      return ref([]);
    if (name === 'contacts/getAppliedContactFilters') return filters;
    if (name === 'customViews/getContactCustomViews') return ref([]);
    if (name === 'contacts/getUIFlags') return ref({});
    return ref(getters[name]);
  },
}));
const stubs = {
  SectionLayout: { template: '<section><slot /></section>' },
  Dialog: true,
  OutlinedSelectField: true,
  OutlinedAttributeField: { template: '<div><slot /></div>' },
  ComboBox: true,
  ConditionRow: true,
  Teleport: true,
};
const render = (component, props = {}) =>
  mount(component, { props, global: { stubs } });
const enabledAccount = () => ({
  id: 1,
  plan_id: 4,
  features: { contact_owner: true },
  contact_owner_available: true,
  contact_owner_enabled: true,
  settings: {},
});
beforeEach(() => {
  vi.clearAllMocks();
  filters.value = [];
  route.params = { accountId: 1 };
  account.value = enabledAccount();
  admin.value = true;
  chat.value = {
    id: 42,
    contact_owner_reservation: {
      owner_id: 9,
      expires_at: '2026-12-14T03:00:00Z',
    },
  };
  mocks.plans.mockResolvedValue({
    data: [{ id: 4, feature_keys: ['contact_owner'] }],
  });
  mocks.update.mockResolvedValue();
  mocks.dispatch.mockResolvedValue();
});

it('uses effective availability across A ? B ? A and preserves saved columns', () => {
  const { contactColumns, contactOwnerEnabled } = useContactOwner();
  const saved = ['name', 'assigned_agent', 'email'];
  const visible = () =>
    resolveVisibleColumns(
      saved,
      contactColumns.value.map(c => c.key)
    );
  expect(visible()).toEqual(saved);
  account.value = {
    id: 2,
    features: { contact_owner: true },
    contact_owner_enabled: false,
  };
  expect(contactOwnerEnabled.value).toBe(false);
  expect(visible()).toEqual(['name', 'email']);
  expect(saved).toEqual(['name', 'assigned_agent', 'email']);
  account.value = enabledAccount();
  expect(visible()).toEqual(saved);
});
it('recognizes only contact owner filters and variables', () => {
  expect(
    hasContactOwnerFilter({ payload: [{ attribute_key: 'assigned_agent_id' }] })
  ).toBe(true);
  expect(hasContactOwnerFilter([{ attributeKey: 'assigned_agent_id' }])).toBe(
    true
  );
  expect(hasContactOwnerFilter([{ attribute_key: 'assignee_id' }])).toBe(false);
  expect(
    isContactOwnerVariable({
      reference: { path: 'contact.assigned_agent.name' },
    })
  ).toBe(true);
  expect(
    isContactOwnerVariable({ reference: { path: 'agent.name' } })
  ).toBeFalsy();
});
it('saves all four strict typed settings with defaults and hides dependent settings', async () => {
  const wrapper = render(Settings);
  await flushPromises();
  await wrapper.get('input[value="reserve"]').setValue();
  await wrapper.get('input[type="number"]').setValue('12');
  await wrapper.get('form').trigger('submit');
  await flushPromises();
  expect(mocks.update).toHaveBeenCalledWith({
    contact_owner_enabled: true,
    contact_owner_auto_set: true,
    contact_owner_offline_policy: 'reserve',
    contact_owner_reservation_minutes: 12,
  });
  await wrapper.findAll('[role="switch"]')[0].trigger('click');
  expect(wrapper.find('fieldset').exists()).toBe(false);
  await wrapper.get('form').trigger('submit');
  expect(mocks.update.mock.calls.at(-1)[0].contact_owner_enabled).toBe(false);
});
it.each(['', '0', '1.5', '1441'])(
  'rejects invalid reservation minutes %s',
  async value => {
    const wrapper = render(Settings);
    await flushPromises();
    await wrapper.get('input[value="reserve"]').setValue();
    await wrapper.get('input[type="number"]').setValue(value);
    await wrapper.get('form').trigger('submit');
    expect(mocks.update).not.toHaveBeenCalled();
    expect(wrapper.get('[role="alert"]').text()).toContain(
      'CONTACT_OWNER.INVALID'
    );
  }
);
it('shows errors after a rejected save', async () => {
  mocks.update.mockRejectedValue(new Error('422'));
  const wrapper = render(Settings);
  await flushPromises();
  await wrapper.get('form').trigger('submit');
  await flushPromises();
  expect(wrapper.get('[role="alert"]').text()).toContain('CONTACT_OWNER.ERROR');
});
it('shows settings for an eligible private plan without requesting the public catalog', async () => {
  account.value = { ...enabledAccount(), plan_id: 99 };
  mocks.plans.mockResolvedValue({ data: [] });
  const wrapper = render(Settings);
  await flushPromises();
  expect(wrapper.find('form').exists()).toBe(true);
  expect(mocks.plans).not.toHaveBeenCalled();
});
it('lets an eligible master-off account reenable without enabling other surfaces before the server response', async () => {
  account.value = {
    ...enabledAccount(),
    contact_owner_enabled: false,
    settings: { contact_owner_enabled: false },
  };
  const wrapper = render(Settings);
  const { contactOwnerEnabled } = useContactOwner();
  await flushPromises();
  expect(wrapper.find('form').exists()).toBe(true);
  expect(wrapper.find('fieldset').exists()).toBe(false);
  expect(contactOwnerEnabled.value).toBe(false);
  await wrapper.findAll('[role="switch"]')[0].trigger('click');
  await wrapper.get('form').trigger('submit');
  await flushPromises();
  expect(mocks.update).toHaveBeenCalledWith(
    expect.objectContaining({ contact_owner_enabled: true })
  );
  expect(contactOwnerEnabled.value).toBe(false);
});
it.each([
  ['override-off', 4],
  ['lower-tier', 2],
])(
  'hides settings for %s despite raw feature and stored master being on',
  async (_reason, planId) => {
    account.value = {
      ...enabledAccount(),
      plan_id: planId,
      contact_owner_available: false,
      contact_owner_enabled: false,
      settings: { contact_owner_enabled: true },
    };
    const wrapper = render(Settings);
    await flushPromises();
    expect(wrapper.find('form').exists()).toBe(false);
    expect(mocks.update).not.toHaveBeenCalled();
  }
);
it('reacts to server availability changes and keeps settings hidden from agents', async () => {
  const wrapper = render(Settings);
  await flushPromises();
  expect(wrapper.find('form').exists()).toBe(true);
  account.value.contact_owner_available = false;
  await flushPromises();
  expect(wrapper.find('form').exists()).toBe(false);
  account.value.contact_owner_available = true;
  await flushPromises();
  expect(wrapper.find('form').exists()).toBe(true);
  admin.value = false;
  await flushPromises();
  expect(wrapper.find('form').exists()).toBe(false);
});
it('avoids agent fetch while disabled and fetches once on activation for admins', async () => {
  account.value.contact_owner_enabled = false;
  const wrapper = render(Selector, { contact: { id: 1 } });
  expect(mocks.dispatch).not.toHaveBeenCalled();
  expect(wrapper.find('outlined-select-field-stub').exists()).toBe(false);
  account.value.contact_owner_enabled = true;
  await flushPromises();
  expect(mocks.dispatch).toHaveBeenCalledTimes(1);
  expect(mocks.dispatch).toHaveBeenCalledWith('agents/get');
});
it('preserves legacy Flow selection with explanation and hides new owner option', async () => {
  account.value.contact_owner_enabled = false;
  const exitPolicy = Object.fromEntries(
    ['on_complete', 'on_handoff', 'on_fail', 'on_human_break'].map(key => [
      key,
      { assignee_mode: 'contact_owner' },
    ])
  );
  const wrapper = render(FlowFooter, { exitPolicy });
  expect(wrapper.text()).toContain('CONTACT_OWNER.FLOW_DISABLED');
  expect(
    wrapper
      .findAllComponents({ name: 'ComboBox' })[1]
      .props('options')
      .some(option => option.value === 'contact_owner')
  ).toBe(false);
  expect(exitPolicy.on_complete.assignee_mode).toBe('contact_owner');
});
it('shows server reservation, takes manually without sending messages, and hides on off/null', async () => {
  const wrapper = render(Reservation);
  expect(wrapper.text()).toContain('CONTACT_OWNER.WAITING');
  await wrapper.get('button').trigger('click');
  await flushPromises();
  expect(mocks.dispatch).toHaveBeenCalledWith('assignAgent', {
    conversationId: 42,
    agentId: 7,
    assigneeType: 'User',
  });
  expect(mocks.dispatch).toHaveBeenCalledTimes(1);
  chat.value.contact_owner_reservation = null;
  await flushPromises();
  expect(wrapper.find('[role="status"]').exists()).toBe(false);
});
it('excludes contact owner discovery before WhatsApp preview but preserves other agent variables', async () => {
  account.value.contact_owner_enabled = false;
  mocks.preview.mockResolvedValue({
    data: { results: [[{ status: 'value', value: 'Ana' }]] },
  });
  const bindings = ref(
    ['contact.assigned_agent.name', 'agent.name'].map(path => ({
      id: path,
      expression: `{{ ${path} }}`,
      reference: { path },
      type: 'text',
      name: path,
      label: path,
    }))
  );
  let result;
  const wrapper = mount({
    setup() {
      result = useSystemVariables(bindings, ref({}), ref(1));
      return () => null;
    },
  });
  await flushPromises();
  expect(mocks.preview.mock.calls[0][0].texts).toEqual(['{{ agent.name }}']);
  expect(result.options.value.map(option => option.id)).toEqual(['agent.name']);
  wrapper.unmount();
});

it('hides saved owner table cells and export choices without deleting preferences', async () => {
  account.value.contact_owner_enabled = false;
  const saved = [...settings.value.contacts_table_columns];
  const table = render(ContactsTable, {
    contacts: [{ id: 1, name: 'Ana', assignedAgent: { name: 'Owner secret' } }],
  });
  expect(table.text()).not.toContain('Owner secret');
  const dialog = render(ContactExportDialog);
  expect(
    dialog
      .findAll('label')
      .some(label => label.text().includes('ASSIGNED_AGENT'))
  ).toBe(false);
  expect(settings.value.contacts_table_columns).toEqual(saved);
  table.unmount();
  dialog.unmount();
});
it('retains owner preference when changing other columns while off', async () => {
  account.value.contact_owner_enabled = false;
  const menu = render(ContactColumnMenu);
  await menu.get('button').trigger('click');
  const checkboxes = menu.findAll('input[type="checkbox"]');
  await checkboxes[1].setValue(false);
  expect(mocks.persist.mock.calls.at(-1)[0].contacts_table_columns).toContain(
    'assigned_agent'
  );
  expect(
    mocks.persist.mock.calls.at(-1)[0].contacts_table_columns
  ).not.toContain('email');
});
it('explains and removes an incompatible saved filter without mounting an unknown condition', async () => {
  account.value.contact_owner_enabled = false;
  const wrapper = render(ContactsFilter, {
    modelValue: [
      {
        attributeKey: 'assigned_agent_id',
        filterOperator: 'equal_to',
        values: [7],
      },
    ],
  });
  expect(wrapper.text()).toContain('CONTACT_OWNER.FILTER_DISABLED');
  expect(wrapper.findComponent({ name: 'ConditionRow' }).exists()).toBe(false);
  const remove = wrapper
    .findAll('button')
    .find(button => button.text().includes('CONTACT_OWNER.REMOVE_FILTER'));
  await remove.trigger('click');
  expect(wrapper.emitted('clearFilters')).toHaveLength(1);
});
it('hides cached contact report owner column while conversation assignee remains visible', async () => {
  account.value.contact_owner_enabled = false;
  const props = {
    widget: { type: 'table', table_kind: 'contacts' },
    result: {
      columns: ['name', 'assignee'],
      rows: [{ name: 'Ana', assignee: 'Owner secret' }],
    },
  };
  const wrapper = render(PanelWidgetCard, props);
  expect(wrapper.text()).not.toContain('Owner secret');
  await wrapper.setProps({
    widget: { type: 'table', table_kind: 'conversations' },
  });
  expect(wrapper.text()).toContain('Owner secret');
});
it('refetches catalog when availability changes and hides stale owner metadata immediately', async () => {
  const owner = {
    id: 'contact.assigned_agent.name',
    reference: { path: 'contact.assigned_agent.name' },
  };
  mocks.catalog.mockResolvedValue({
    data: {
      variables: [
        owner,
        { id: 'agent.name', reference: { path: 'agent.name' } },
      ],
    },
  });
  let catalog;
  mount({
    setup() {
      catalog = useVariableCatalog('owner-test');
      return () => null;
    },
  });
  await flushPromises();
  expect(catalog.variables.value).toHaveLength(2);
  account.value.contact_owner_enabled = false;
  await flushPromises();
  expect(catalog.variables.value.map(variable => variable.id)).toEqual([
    'agent.name',
  ]);
  expect(mocks.catalog).toHaveBeenCalledTimes(2);
  mocks.catalog.mockResolvedValue({
    data: {
      variables: [owner, { id: 'contact.custom_attribute.new_field' }],
    },
  });
  account.value.contact_owner_enabled = true;
  await flushPromises();
  expect(mocks.catalog).toHaveBeenCalledTimes(3);
  expect(catalog.variables.value.map(variable => variable.id)).toEqual([
    'contact.assigned_agent.name',
    'contact.custom_attribute.new_field',
  ]);
});
it('keeps the reservation visible and reports error after rejected manual take', async () => {
  mocks.dispatch.mockRejectedValue(new Error('403'));
  const wrapper = render(Reservation);
  await wrapper.get('button').trigger('click');
  await flushPromises();
  expect(wrapper.text()).toContain('CONTACT_OWNER.WAITING');
  expect(chat.value.contact_owner_reservation.owner_id).toBe(9);
});

it('does not submit a hidden invalid duration when the policy changes back to normal', async () => {
  const wrapper = render(Settings);
  await flushPromises();
  await wrapper.get('input[value="reserve"]').setValue();
  await wrapper.get('input[type="number"]').setValue('1.5');
  await wrapper.get('input[value="normal"]').setValue();
  await wrapper.get('form').trigger('submit');
  await flushPromises();
  expect(mocks.update.mock.calls[0][0]).not.toHaveProperty(
    'contact_owner_reservation_minutes'
  );
});
