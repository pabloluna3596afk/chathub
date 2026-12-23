import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import workspace from 'dashboard/i18n/locale/en/panelWorkspace.json';
import reportRoutes from '../../reports.routes';
import PanelSharing from '../components/PanelSharing.vue';

const DialogStub = {
  name: 'Dialog',
  props: ['disableConfirmButton'],
  emits: ['confirm'],
  methods: { open() {}, close() {} },
  template: '<div><slot /></div>',
};

it('opens shared panels to custom roles but keeps creation for administrators', () => {
  const routes = reportRoutes.routes.flatMap(route => route.children);
  const permissions = name =>
    routes.find(route => route.name === name).meta.permissions;
  ['report_panels_index', 'report_panels_show'].forEach(name =>
    expect(permissions(name)).toEqual(['administrator', 'agent', 'custom_role'])
  );
  expect(permissions('report_panels_new')).toEqual(['administrator']);
});

it('leaves out recipients that no longer exist', async () => {
  const wrapper = mount(PanelSharing, {
    props: {
      sharing: { mode: 'agents', agent_ids: [1, 9] },
      options: { teams: [], agents: [{ id: 1, name: 'Ana' }] },
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...en, ...workspace } },
        }),
      ],
      stubs: { Dialog: DialogStub, PanelSelect: true },
    },
  });
  wrapper.vm.open();
  await wrapper.vm.$nextTick();
  const dialog = wrapper.getComponent(DialogStub);
  dialog.vm.$emit('confirm');
  expect(wrapper.emitted('update').at(-1)).toEqual([
    { mode: 'agents', agent_ids: [1] },
  ]);
  expect(wrapper.findComponent({ name: 'Checkbox' }).props('modelValue')).toBe(
    true
  );
  await wrapper.get('input').setValue(false);
  expect(dialog.props('disableConfirmButton')).toBe(true);
});
