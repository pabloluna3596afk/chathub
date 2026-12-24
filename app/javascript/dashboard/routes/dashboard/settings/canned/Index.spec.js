import { shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import VueDOMPurifyHTML from 'vue-dompurify-html';
import { describe, expect, it, vi } from 'vitest';
import cannedMgmtEn from 'dashboard/i18n/locale/en/cannedMgmt.json';
import cannedMgmtEs from 'dashboard/i18n/locale/es/cannedMgmt.json';
import Index from './Index.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsFilterDropdown from '../components/SettingsFilterDropdown.vue';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ToolCards from 'dashboard/components-next/ToolList/ToolCards.vue';

const device = vi.hoisted(() => ({ mobile: true }));
vi.mock('@vueuse/core', async importOriginal => {
  const { ref } = await import('vue');
  return {
    ...(await importOriginal()),
    useBreakpoints: () => ({ smaller: () => ref(device.mobile) }),
  };
});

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
  it('passes account-locale labels and custom attributes to the card wall', () => {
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
          ToolCards: false,
        },
      },
    });
    const labels = wrapper.findComponent(ToolCards).props('variableLabels');

    expect(labels['contact.name']).toBe('Nombre del contacto');
    expect(labels['conversation.inbox_name']).toBe(
      'Bandeja de la conversación'
    );
    expect(labels['account.name']).toBe('Nombre de la cuenta');
    expect(labels["contact.custom_attribute['plan']"]).toBe('Plan');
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
          ToolCards: false,
        },
      },
    });
    const cards = wrapper.findComponent(ToolCards);
    const item = cards.props('items')[0];
    const actions = cards.props('actions');
    const visible = key => actions.find(a => a.key === key).visible(item);

    expect(visible('move-to-account')).toBe(true);
    expect(visible('move-to-personal')).toBe(false);
    expect(visible('approve-global')).toBe(false);
    expect(actions.find(a => a.key === 'move-to-account').label).toBe(
      'Pasar a la cuenta'
    );

    cards.vm.$emit('action', { action: 'move-to-account', item });
    await wrapper.vm.$nextTick();
    expect(dispatchMock).toHaveBeenCalledWith('approveCannedResponse', {
      id: 1,
      visibility: 'global',
    });
    wrapper.unmount();
  });
});

it('shows the shared desktop list, sorts, and opens the complete response card', async () => {
  device.mobile = false;
  const wrapper = shallowMount(Index, {
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: cannedMgmtEn },
        }),
        VueDOMPurifyHTML,
      ],
      stubs: {
        SettingsLayout: { template: '<div><slot name="body"/></div>' },
        WootModal: { template: '<div><slot/></div>' },
      },
    },
  });
  const table = wrapper.getComponent(CompactTable);
  const row = table.props('rows')[0];
  expect(table.props('rowLabel')(row)).toBe('greeting');
  expect(
    table
      .props('rowActions')(row)
      .map(action => action.action)
  ).toContain('move-to-account');
  expect(wrapper.findComponent(ToolCards).exists()).toBe(false);
  await table.vm.$emit('update:sort', { sort: 'short_code', order: '-' });
  expect(table.props('activeOrdering')).toBe('-');
  await table.vm.$emit('rowClick', row);
  const detail = wrapper.getComponent(ToolCards);
  expect(detail.props('items')).toEqual([row]);
  expect(detail.props('separateMetadata')).toBe(true);
  expect(detail.props('copyLabel')).toBe(
    cannedMgmtEn.CANNED_MGMT.CARDS.COPY_TEXT
  );
  expect(detail.props('variableLabels')['contact.name']).toBeTruthy();
  wrapper.unmount();
  device.mobile = true;
});

it('shares the macro search width and keeps category filtering and clearing wired', async () => {
  device.mobile = false;
  const wrapper = shallowMount(Index, {
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: cannedMgmtEn },
        }),
        VueDOMPurifyHTML,
      ],
      stubs: {
        SettingsLayout: {
          template: '<div><slot name="header"/><slot name="body"/></div>',
        },
        BaseSettingsHeader: false,
        CustomBrandPolicyWrapper: { template: '<div><slot/></div>' },
      },
    },
  });
  const header = wrapper.getComponent(BaseSettingsHeader);
  const search = header.getComponent(SearchInput);
  expect(search.classes()).toContain('sm:w-56');
  expect(search.props('clearable')).toBe(true);
  const category = wrapper
    .findAllComponents(SettingsFilterDropdown)
    .find(filter => filter.props('actionKey') === 'category');
  expect(category.attributes('aria-label')).toBe('Category');
  await category.vm.$emit('update:modelValue', 'missing');
  expect(wrapper.findComponent(CompactTable).exists()).toBe(false);
  expect(wrapper.text()).toContain(cannedMgmtEn.CANNED_MGMT.NO_RESULTS);
  await category.vm.$emit('update:modelValue', 'all');
  await header.vm.$emit('update:searchQuery', 'missing');
  expect(wrapper.findComponent(CompactTable).exists()).toBe(false);
  expect(wrapper.text()).toContain(cannedMgmtEn.CANNED_MGMT.NO_RESULTS);
  await header.vm.$emit('update:searchQuery', '');
  expect(wrapper.getComponent(CompactTable).props('rows')).toHaveLength(1);
  wrapper.unmount();
  device.mobile = true;
});
