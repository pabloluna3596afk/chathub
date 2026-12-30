import { mount, shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import VueDOMPurifyHTML from 'vue-dompurify-html';
import { describe, expect, it, vi } from 'vitest';
import cannedMgmtEn from 'dashboard/i18n/locale/en/cannedMgmt.json';
import cannedMgmtEs from 'dashboard/i18n/locale/es/cannedMgmt.json';
import Index from './Index.vue';
import CannedResponseView from './CannedResponseView.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: { value: false } }),
}));
const records = [
  {
    id: 1,
    short_code: 'horario',
    content: 'Atendemos de lunes a viernes de 8:00 a 18:00 en la sede central.',
    visibility: 'global',
    approval_status: 'approved',
    created_by_id: 99,
    files: [
      {
        signed_id: 'a',
        filename: 'tarifas.pdf',
        file_url: 'http://x/tarifas.pdf',
      },
    ],
  },
  {
    id: 2,
    short_code: 'mia',
    content: 'Hola',
    visibility: 'personal',
    approval_status: 'approved',
    created_by_id: 7,
  },
];
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn() }),
  useStoreGetters: () => ({
    getSortedCannedResponses: { value: () => records },
    getUIFlags: { value: { fetchingList: false } },
  }),
  useMapGetter: key =>
    ({
      getCurrentUser: { value: { id: 7 } },
      getCurrentAccount: { value: { locale: 'es' } },
      'attributes/getAttributes': { value: [] },
    })[key],
}));

const i18n = createI18n({
  legacy: false,
  locale: 'es',
  messages: { en: cannedMgmtEn, es: cannedMgmtEs },
});

describe('canned responses for an agent', () => {
  const mountIndex = () =>
    shallowMount(Index, {
      global: {
        plugins: [i18n, VueDOMPurifyHTML],
        stubs: {
          SettingsLayout: {
            template: '<div><slot name="header"/><slot name="body"/></div>',
          },
        },
      },
    });

  it('offers View, not administrator actions, on an account response', () => {
    const wrapper = mountIndex();
    const table = wrapper.findComponent(ListTable);
    const actions = table.vm.$attrs['row-actions'](records[0]).map(
      a => a.action
    );

    expect(actions).toContain('view');
    expect(actions).not.toContain('delete');
    expect(actions).not.toContain('approve-global');
    wrapper.unmount();
  });

  it('opens the read-only view on row click without edit permission', async () => {
    const wrapper = mountIndex();
    wrapper.findComponent(ListTable).vm.$emit('rowClick', records[0]);
    await wrapper.vm.$nextTick();

    expect(wrapper.vm.showViewPopup).toBe(true);
    wrapper.unmount();
  });

  it('lets the agent edit their own response and hides View for it', async () => {
    const wrapper = mountIndex();
    const table = wrapper.findComponent(ListTable);
    const actions = table.vm.$attrs['row-actions'](records[1]).map(
      a => a.action
    );

    expect(actions).not.toContain('view');
    expect(actions).toContain('delete');
    table.vm.$emit('rowClick', records[1]);
    await wrapper.vm.$nextTick();

    expect(wrapper.vm.showViewPopup).toBe(false);
    expect(wrapper.vm.showEditPopup).toBe(true);
    wrapper.unmount();
  });

  it('shows the full text and the attachments', () => {
    const wrapper = mount(CannedResponseView, {
      props: { cannedResponse: records[0] },
      global: {
        plugins: [i18n],
        stubs: { Modal: { template: '<div><slot/></div>' } },
      },
    });

    expect(wrapper.get('[data-testid="canned-view-text"]').text()).toContain(
      'en la sede central.'
    );
    expect(wrapper.find('a[href="http://x/tarifas.pdf"]').exists()).toBe(true);
  });
});
