import { computed } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import workspace from 'dashboard/i18n/locale/en/panelWorkspace.json';
import Index from '../Index.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import API from 'dashboard/api/savedReportPanels';

const state = vi.hoisted(() => ({ admin: true, alert: vi.fn() }));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: computed(() => state.admin) }),
}));
vi.mock('vue-router', () => ({
  onBeforeRouteLeave: vi.fn(),
  useRouter: () => ({ push: vi.fn() }),
}));
vi.mock('shared/composables/useLocale', () => ({
  useLocale: () => ({ resolvedLocale: { value: 'en' } }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountScopedRoute: name => ({ name }) }),
}));
vi.mock('dashboard/composables', () => ({
  useAlert: (...args) => state.alert(...args),
}));
vi.mock('dashboard/api/savedReportPanels', () => ({
  default: { get: vi.fn(), delete: vi.fn() },
}));

const options = () => ({
  global: {
    plugins: [
      createI18n({
        legacy: false,
        locale: 'en',
        messages: { en: { ...en, ...workspace } },
      }),
    ],
    stubs: {
      Icon: true,
      Spinner: true,
      Teleport: true,
      TeleportWithDirection: { template: '<div><slot /></div>' },
    },
  },
});
const requestDelete = async wrapper => {
  const table = wrapper.getComponent(CompactTable);
  table.vm.$emit('action', { row: table.props('rows')[0], action: 'delete' });
  await flushPromises();
};
const panel = {
  id: 42,
  name: 'Support panel',
  can_edit: true,
  date_preset: 'today',
  widgets: [],
  filters: [],
  updated_at: 1797253200,
};
beforeEach(() => {
  state.admin = true;
  API.get.mockResolvedValue({ data: [panel] });
  API.delete.mockResolvedValue({ status: 204 });
  HTMLDialogElement.prototype.showModal = function showModal() {
    this.open = true;
  };
  HTMLDialogElement.prototype.close = function close() {
    this.open = false;
  };
});

it('requires confirmation and removes a successfully deleted panel from the list', async () => {
  const wrapper = mount(Index, options());
  await flushPromises();
  await requestDelete(wrapper);
  expect(API.delete).not.toHaveBeenCalled();
  const dialog = wrapper.getComponent({ name: 'Dialog' });
  expect(dialog.props('description')).toContain('Support panel');
  dialog.vm.$emit('confirm');
  await flushPromises();
  expect(API.delete).toHaveBeenCalledWith(42);
  expect(wrapper.text()).not.toContain('Support panel');
  wrapper.unmount();
});

it('keeps a panel visible after an API error', async () => {
  API.delete.mockRejectedValue({ response: { status: 403 } });
  const wrapper = mount(Index, options());
  await flushPromises();
  await requestDelete(wrapper);
  wrapper.getComponent({ name: 'Dialog' }).vm.$emit('confirm');
  await flushPromises();
  expect(wrapper.get('table').text()).toContain('Support panel');
  expect(state.alert).toHaveBeenCalledWith(
    workspace.PANEL_WORKSPACE.DELETE_ERROR
  );
  wrapper.unmount();
});

it('does not expose or execute deletion for a reader', async () => {
  state.admin = false;
  API.get.mockResolvedValue({ data: [{ ...panel, can_edit: false }] });
  const wrapper = mount(Index, options());
  await flushPromises();
  expect(wrapper.find('tbody [aria-haspopup]').exists()).toBe(false);
  await requestDelete(wrapper);
  expect(wrapper.get('dialog').element.open).toBe(false);
  expect(API.delete).not.toHaveBeenCalled();
  wrapper.unmount();
});

it('offers edit, favorite and a separate red delete to administrators', async () => {
  const wrapper = mount(Index, options());
  await flushPromises();
  await wrapper.get('tbody [aria-haspopup]').trigger('click');
  await flushPromises();
  const buttons = wrapper.findAll('[data-menu-popover] button');
  expect(buttons.map(button => button.text())).toEqual([
    'Edit',
    'Favorite',
    'Delete panel',
  ]);
  expect(buttons.at(-1).classes()).toContain('!text-n-ruby-11');
  wrapper.unmount();
});
