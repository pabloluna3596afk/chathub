import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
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
