import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import es from 'dashboard/i18n/locale/es/report.json';
import BlockInspector from '../components/BlockInspector.vue';
import { newBlock } from '../panelBlocks';

vi.mock('dashboard/composables/useContactOwner', () => ({
  useContactOwner: () => ({ contactOwnerEnabled: { value: true } }),
}));

const mountInspector = group => {
  const widget = newBlock('bars');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'conversations_count',
    group,
  });
  return mount(BlockInspector, {
    props: {
      widget,
      catalog: {
        sources: { conversations: ['conversations_count'] },
        groups: ['none', 'inbox', 'agent', 'day', 'week', 'month'],
        attributes: [],
      },
      inboxes: [],
      panel: {},
    },
    global: {
      plugins: [createI18n({ legacy: false, locale: 'es', messages: { es } })],
      stubs: { Icon: true, MenuPopover: true },
    },
  });
};
const splitLabel = (wrapper, group) =>
  wrapper
    .findAllComponents({ name: 'PanelSelect' })
    .find(item => item.props('label') === 'Separar por')
    .props('options')
    .find(option => option.value === group).label;

it.each([
  ['day', 'Por día'],
  ['week', 'Por semana'],
  ['month', 'Por mes'],
])('describes a chart by %s in date order', (group, label) => {
  const wrapper = mountInspector(group);
  expect(splitLabel(wrapper, group)).toBe(label);
  expect(wrapper.text()).toContain('en orden de fecha');
  expect(wrapper.text()).not.toContain('de mayor a menor');
});

it('keeps the value order hint for inboxes', () => {
  expect(mountInspector('inbox').text()).toContain('de mayor a menor');
});
