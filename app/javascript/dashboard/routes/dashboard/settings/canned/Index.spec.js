import { shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import VueDOMPurifyHTML from 'vue-dompurify-html';
import { describe, expect, it, vi } from 'vitest';
import cannedMgmtEn from 'dashboard/i18n/locale/en/cannedMgmt.json';
import cannedMgmtEs from 'dashboard/i18n/locale/es/cannedMgmt.json';
import Index from './Index.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';

const dispatchMock = vi.hoisted(() => vi.fn());
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: { value: true } }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: dispatchMock }),
  useStoreGetters: () => ({
    getSortedCannedResponses: {
      value: () => [
        {
          id: 1,
          short_code: 'greeting',
          content: '{{ contact.name }} {{ conversation.inbox_name }}',
          category: 'Support',
          visibility: 'personal',
          approval_status: 'approved',
          created_by_id: 3,
        },
      ],
    },
    getUIFlags: { value: { fetchingList: false } },
  }),
  useMapGetter: key =>
    ({
      getCurrentUser: { value: { id: 3 } },
      getCurrentAccount: { value: { locale: 'es' } },
      'attributes/getAttributes': {
        value: [{ attribute_key: 'plan', attribute_display_name: 'Plan' }],
      },
    })[key],
}));

describe('canned response settings', () => {
  it('offers the table filters an administrator needs', () => {
    const wrapper = shallowMount(Index, {
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'es',
            messages: { en: cannedMgmtEn, es: cannedMgmtEs },
          }),
          VueDOMPurifyHTML,
        ],
        stubs: {
          SettingsLayout: {
            template: '<div><slot name="header"/><slot name="body"/></div>',
          },
        },
      },
    });
    const columns = wrapper.findComponent(ListTable).props('columns');
    const filtered = columns.filter(column => column.filter).map(c => c.key);

    expect(filtered).toEqual(['category', 'visibility', 'approval_status']);
    wrapper.unmount();
  });

  it('lets an administrator move an approved response between personal and account', async () => {
    const i18n = createI18n({
      legacy: false,
      locale: 'es',
      messages: { en: cannedMgmtEn, es: cannedMgmtEs },
    });
    const wrapper = shallowMount(Index, {
      global: {
        plugins: [i18n, VueDOMPurifyHTML],
        stubs: {
          SettingsLayout: {
            template: '<div><slot name="header"/><slot name="body"/></div>',
          },
        },
      },
    });
    const table = wrapper.findComponent(ListTable);
    const item = table.props('rows')[0];
    const actions = table.vm.$attrs['row-actions'](item);
    const has = key => actions.some(a => a.action === key);

    expect(has('move-to-account')).toBe(true);
    expect(has('move-to-personal')).toBe(false);
    expect(has('approve-global')).toBe(false);
    expect(has('copy')).toBe(true);
    expect(actions.find(a => a.action === 'move-to-account').label).toBe(
      'Pasar a la cuenta'
    );

    table.vm.$emit('action', { action: 'move-to-account', row: item });
    await wrapper.vm.$nextTick();
    expect(dispatchMock).toHaveBeenCalledWith('approveCannedResponse', {
      id: 1,
      visibility: 'global',
    });
    wrapper.unmount();
  });
});
