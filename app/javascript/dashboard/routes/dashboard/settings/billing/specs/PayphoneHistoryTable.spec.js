import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import PayphoneHistoryTable from '../components/PayphoneHistoryTable.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import esSettings from 'dashboard/i18n/locale/es/settings.json';

vi.mock('vue-router', () => ({ useRoute: () => ({ path: '/billing' }) }));

const payments = [
  {
    id: 1,
    created_at: '2026-12-01T10:00:00Z',
    plan: 'Pro',
    status: 'approved',
    amount: 123456,
    currency: 'USD',
    client_transaction_id: 'tx-1',
  },
  {
    id: 2,
    created_at: '2026-11-01T10:00:00Z',
    plan: 'Basic',
    status: 'failed',
    amount: 5000,
    currency: 'USD',
    client_transaction_id: 'tx-2',
  },
];

it('lists the payments with the shared table, accounting amounts and no changed data', () => {
  const wrapper = mount(PayphoneHistoryTable, {
    props: { payments },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'es',
          messages: { es: esSettings },
        }),
      ],
      stubs: { ListTable: true },
    },
  });
  const table = wrapper.getComponent(ListTable);
  expect(table.props('rows')).toEqual(payments);
  const [date, plan, status, amount] = table.props('columns');
  expect(date.label).toBe('Fecha');
  expect(plan.value(payments[0])).toBe('Pro');
  expect(status.value(payments[1])).toBe('Fallido');
  expect(amount.numeric).toBe(true);
  expect(amount.value(payments[0])).toBe('$1.234,56');
  expect(amount.sortValue(payments[0])).toBe(123456);
  expect(date.sortValue(payments[0])).toBeGreaterThan(
    date.sortValue(payments[1])
  );
});
