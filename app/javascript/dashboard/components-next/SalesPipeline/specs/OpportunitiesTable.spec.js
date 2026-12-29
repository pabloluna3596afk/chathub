import { shallowMount } from '@vue/test-utils';
import { OPPORTUNITY_SORT_ORDERS } from 'dashboard/helper/opportunityOrder';
import OpportunitiesTable from '../OpportunitiesTable.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import { withFullI18n } from 'test-i18n';

withFullI18n('es');
vi.mock('vuex', () => ({
  useStore: () => ({
    getters: { 'opportunities/getUIFlags': { isMutating: false } },
  }),
}));
vi.mock('dashboard/composables/useCalendarTime', () => ({
  useCalendarTime: () => ({ formatEventWhen: value => value }),
}));

describe('sales table column contract', () => {
  it.each(OPPORTUNITY_SORT_ORDERS)(
    'delegates visibility and sizing to the common table for %s',
    sortOrder => {
      const wrapper = shallowMount(OpportunitiesTable, {
        props: {
          opportunities: [],
          sortOrder,
          showInbox: true,
          showStatus: true,
        },
      });
      const table = wrapper.findComponent(CompactTable);
      const columns = table.props('columns');
      expect(
        columns
          .filter(column => column.priority === 'essential')
          .map(column => column.key)
      ).toEqual(['name', 'stage', 'amount']);
      expect(
        columns
          .filter(column => column.priority === 'useful')
          .map(column => column.key)
      ).toEqual(['movement', 'owner']);
      expect(
        columns
          .filter(column => column.priority === 'extra')
          .map(column => column.key)
      ).toEqual(['inbox', 'status', 'source']);
      expect(columns.every(column => column.minWidth > 0)).toBe(true);
      expect(
        columns.slice(1).every(column => column.maxWidth >= column.minWidth)
      ).toBe(true);
      expect(table.props('stacked')).toBe(false);
      table.vm.$emit('sortVisibilityChange', false);
      expect(wrapper.emitted('sortVisibilityChange')).toEqual([[false]]);
      wrapper.unmount();
    }
  );
});
