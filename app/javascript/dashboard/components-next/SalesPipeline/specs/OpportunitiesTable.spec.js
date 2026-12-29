import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import {
  OPPORTUNITY_SORT_ORDERS,
  opportunityTableSort,
} from 'dashboard/helper/opportunityOrder';
import OpportunitiesTable from '../OpportunitiesTable.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import { withFullI18n } from 'test-i18n';

withFullI18n('es');
const size = vi.hoisted(() => ({ width: null }));
vi.mock('@vueuse/core', async importOriginal => ({
  ...(await importOriginal()),
  useElementSize: () => ({ width: size.width }),
}));
vi.mock('vuex', () => ({
  useStore: () => ({
    getters: { 'opportunities/getUIFlags': { isMutating: false } },
  }),
}));
vi.mock('dashboard/composables/useCalendarTime', () => ({
  useCalendarTime: () => ({ formatEventWhen: value => value }),
}));

describe('sales table available space', () => {
  beforeEach(() => {
    size.width = ref(340);
  });

  it.each(
    OPPORTUNITY_SORT_ORDERS.flatMap(sortOrder =>
      [false, true].map(canDelete => ({ sortOrder, canDelete }))
    )
  )(
    'budgets visible columns for $sortOrder (delete=$canDelete)',
    async ({ sortOrder, canDelete }) => {
      const wrapper = shallowMount(OpportunitiesTable, {
        props: { opportunities: [], narrow: true, canDelete, sortOrder },
      });
      await Array.from({ length: 47 }, (_, index) => 480 + index * 20).reduce(
        async (previous, width) => {
          await previous;
          size.width.value = width;
          await wrapper.vm.$nextTick();
          const columns = wrapper.findComponent(CompactTable).props('columns');
          const required = new Set([
            'name',
            'stage',
            'amount',
            opportunityTableSort(sortOrder).sort,
          ]);
          expect(columns.map(column => column.key)).toEqual(
            expect.arrayContaining([...required])
          );
          const contact = columns.find(column => column.key === 'name');
          const contactWidth = Number(contact.class.match(/w-(\d+)/)[1]) / 4;
          expect(contactWidth).toBeGreaterThanOrEqual(9);
          if (contactWidth < 16)
            expect(columns.every(column => required.has(column.key))).toBe(
              true
            );
        },
        Promise.resolve()
      );
      wrapper.unmount();
    }
  );

  it.each([
    [600, 'name_asc', true, false],
    [600, 'owner_asc', true, true],
    [600, 'owner_asc', false, false],
    [652, 'owner_asc', true, false],
  ])(
    'chooses cards from the required widths at %s with %s (delete=%s)',
    (width, sortOrder, canDelete, stacked) => {
      size.width.value = width;
      const wrapper = shallowMount(OpportunitiesTable, {
        props: { opportunities: [], narrow: true, sortOrder, canDelete },
      });
      expect(wrapper.findComponent(CompactTable).props('stacked')).toBe(
        stacked
      );
      wrapper.unmount();
    }
  );

  it('keeps contact, stage and amount while hiding movement when it does not fit', () => {
    const wrapper = shallowMount(OpportunitiesTable, {
      props: {
        opportunities: [],
        narrow: true,
        canDelete: true,
        sortOrder: 'name_asc',
      },
    });
    expect(
      wrapper
        .findComponent(CompactTable)
        .props('columns')
        .map(c => c.key)
    ).toEqual(['name', 'stage', 'amount']);
    wrapper.unmount();
  });

  it('keeps the sorted movement column at the smallest panel width', () => {
    size.width.value = 364;
    const wrapper = shallowMount(OpportunitiesTable, {
      props: {
        opportunities: [],
        narrow: true,
        canDelete: true,
        sortOrder: 'recent_movement',
      },
    });
    expect(
      wrapper
        .findComponent(CompactTable)
        .props('columns')
        .map(c => c.key)
    ).toEqual(['name', 'stage', 'movement', 'amount']);
    wrapper.unmount();
  });

  it('restores movement when the same table grows and removes it when it shrinks', async () => {
    const wrapper = shallowMount(OpportunitiesTable, {
      props: {
        opportunities: [],
        narrow: true,
        canDelete: true,
        sortOrder: 'amount_desc',
      },
    });
    size.width.value = 790;
    await wrapper.vm.$nextTick();
    expect(
      wrapper
        .findComponent(CompactTable)
        .props('columns')
        .map(c => c.key)
    ).toEqual(['name', 'stage', 'movement', 'amount']);
    size.width.value = 340;
    await wrapper.vm.$nextTick();
    expect(
      wrapper
        .findComponent(CompactTable)
        .props('columns')
        .map(c => c.key)
    ).toEqual(['name', 'stage', 'amount']);
    wrapper.unmount();
  });

  it.each(['owner', 'source', 'inbox', 'status'])(
    'preserves the active %s sort in a narrow table',
    key => {
      size.width.value = 364;
      const wrapper = shallowMount(OpportunitiesTable, {
        props: {
          opportunities: [],
          narrow: true,
          canDelete: false,
          sortOrder: `${key}_asc`,
        },
      });
      expect(
        wrapper
          .findComponent(CompactTable)
          .props('columns')
          .map(c => c.key)
      ).toEqual(expect.arrayContaining(['name', 'stage', 'amount', key]));
      wrapper.unmount();
    }
  );
});
