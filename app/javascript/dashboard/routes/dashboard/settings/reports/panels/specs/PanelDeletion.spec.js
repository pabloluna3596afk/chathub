import { computed } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import workspace from 'dashboard/i18n/locale/en/panelWorkspace.json';
import Index from '../Index.vue';
import PanelRowActions from '../components/PanelRowActions.vue';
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
  wrapper.findAllComponents(PanelRowActions)[0].vm.$emit('delete');
  await flushPromises();
  expect(API.delete).not.toHaveBeenCalled();
  const dialog = wrapper.getComponent({ name: 'Dialog' });
  expect(dialog.props('description')).toContain('Support panel');
  dialog.vm.$emit('confirm');
  await flushPromises();
  expect(API.delete).toHaveBeenCalledWith(42);
  expect(wrapper.findAllComponents(PanelRowActions)).toHaveLength(0);
  wrapper.unmount();
});

it('keeps a panel visible after an API error', async () => {
  API.delete.mockRejectedValue({ response: { status: 403 } });
  const wrapper = mount(Index, options());
  await flushPromises();
  wrapper.findAllComponents(PanelRowActions)[0].vm.$emit('delete');
  await flushPromises();
  wrapper.getComponent({ name: 'Dialog' }).vm.$emit('confirm');
  await flushPromises();
  expect(wrapper.findAllComponents(PanelRowActions).length).toBeGreaterThan(0);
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
  const actions = wrapper.findAllComponents(PanelRowActions)[0];
  expect(actions.props('canEdit')).toBe(false);
  actions.vm.$emit('delete');
  await flushPromises();
  expect(wrapper.get('dialog').element.open).toBe(false);
  expect(API.delete).not.toHaveBeenCalled();
  wrapper.unmount();
});

it('styles delete as a destructive menu action for administrators only', async () => {
  const wrapper = mount(PanelRowActions, {
    ...options(),
    props: { panel, canEdit: true },
  });
  await wrapper.get('button').trigger('click');
  const remove = wrapper
    .findAll('button')
    .find(button => button.text() === 'Delete panel');
  expect(remove.classes().some(name => name.includes('text-n-ruby-11'))).toBe(
    true
  );
  const buttons = wrapper.findAll('[data-menu-popover] button');
  expect(buttons.at(-1).text()).toBe('Delete panel');
  expect(wrapper.find('[data-menu-popover] .h-px').exists()).toBe(true);
  const icons = wrapper.findAll('[data-menu-popover] icon-stub');
  expect(icons.at(0).classes()).toContain('text-n-slate-11');
  expect(icons.at(-1).classes()).not.toContain('text-n-slate-11');
  await wrapper.setProps({ canEdit: false });
  expect(
    wrapper.findAll('button').some(button => button.text() === 'Delete panel')
  ).toBe(false);
  wrapper.unmount();
});

it('keeps the name and the menu of a mobile card on the same line', async () => {
  const wrapper = mount(Index, options());
  await flushPromises();
  const line = wrapper.get('[data-testid="panel-card"] .flex.items-center');
  expect(line.text()).toContain('Support panel');
  expect(line.findComponent(PanelRowActions).exists()).toBe(true);
  wrapper.unmount();
});
