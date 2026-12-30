import { reactive, ref } from 'vue';
import { useContactPermissions } from '../useContactPermissions';
let permissions;
let account;
let exportPlan;
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: ref(account),
    isCloudFeatureEnabled: () => exportPlan.value,
  }),
}));
vi.mock('dashboard/composables/usePolicy', () => ({
  usePolicy: () => ({
    checkPermissions: required =>
      required.some(p => permissions.value.includes(p)),
  }),
}));
beforeEach(() => {
  permissions = ref(['agent']);
  account = reactive({
    settings: { agent_contact_visibility: 'all', agent_contact_export: false },
  });
  exportPlan = ref(true);
});
it('reflects changed agent settings and the export plan reactively', () => {
  const { visibility, canExportContacts } = useContactPermissions();
  expect(visibility.value).toBe('all');
  expect(canExportContacts.value).toBe(false);
  account.settings.agent_contact_visibility = 'inbox';
  account.settings.agent_contact_export = true;
  expect(visibility.value).toBe('inbox');
  expect(canExportContacts.value).toBe(true);
  exportPlan.value = false;
  expect(canExportContacts.value).toBe(false);
});
it.each([
  [['administrator'], 'all', true],
  [['custom_role', 'contact_manage'], 'all', true],
  [['custom_role', 'contact_view_all'], 'all', false],
  [['custom_role', 'contact_view_inbox', 'contact_export'], 'inbox', true],
  [['custom_role', 'contact_export'], 'none', false],
  [['custom_role', 'conversation_manage'], 'none', false],
])('honors the role contract %j', (value, scope, downloads) => {
  permissions.value = value;
  const { visibility, canExportContacts } = useContactPermissions();
  expect(visibility.value).toBe(scope);
  expect(canExportContacts.value).toBe(downloads);
});
