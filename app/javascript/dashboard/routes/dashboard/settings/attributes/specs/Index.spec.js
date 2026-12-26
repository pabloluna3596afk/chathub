import { shallowMount, flushPromises } from '@vue/test-utils';
import { h } from 'vue';
import { createStore } from 'vuex';
import { createI18n } from 'vue-i18n';
import Index from '../Index.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import es from 'dashboard/i18n/locale/es/attributesMgmt.json';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('../../components/BaseSettingsHeader.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: { value: { settings: {} } } }),
}));

it('translates type badges and duplicates every type using its API identifier', async () => {
  const records = [
    'text',
    'number',
    'currency',
    'percent',
    'link',
    'date',
    'list',
    'checkbox',
    'datetime',
    'multi_list',
  ].map((type, id) => ({
    id,
    attribute_display_type: type,
    attribute_model: 'conversation_attribute',
    attribute_display_name: `DEMO ${type}`,
    attribute_key: `demo_${type}`,
  }));
  const store = createStore({
    getters: {
      'attributes/getUIFlags': () => ({}),
      'attributes/getAttributesByModel': () => () => records,
      'inboxes/getInboxes': () => [],
    },
    actions: { 'attributes/get': vi.fn() },
  });
  const dispatch = vi.spyOn(store, 'dispatch').mockResolvedValue();
  const wrapper = shallowMount(Index, {
    global: {
      plugins: [
        store,
        createI18n({ legacy: false, locale: 'es', messages: { es } }),
      ],
      stubs: {
        SettingsLayout: {
          render() {
            return h('div', this.$slots.body());
          },
        },
      },
    },
  });
  const table = wrapper.getComponent(CompactTable);
  const rows = table.props('rows');
  expect(rows).toHaveLength(10);
  expect(
    rows.find(row => row.attribute_display_type === 'currency')
  ).toMatchObject({
    type: 'Moneda',
    value: 'demo_currency',
    attribute_display_type: 'currency',
  });
  expect(
    rows.find(row => row.attribute_display_type === 'multi_list').type
  ).toBe('Lista multi-selecci\u00f3n');
  rows.forEach(row => table.vm.$emit('action', { row, action: 'duplicate' }));
  await flushPromises();
  rows.forEach(row => {
    expect(dispatch).toHaveBeenCalledWith(
      'attributes/create',
      expect.objectContaining({
        attribute_display_type: row.attribute_display_type,
        attribute_display_name: `${row.attribute_display_name} (copia)`,
      })
    );
  });
  wrapper.unmount();
});
