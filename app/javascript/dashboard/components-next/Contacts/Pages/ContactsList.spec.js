import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import ContactsList from './ContactsList.vue';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';

const viewport = vi.hoisted(() => ({ isMobile: true }));
vi.mock('@vueuse/core', async importOriginal => ({
  ...(await importOriginal()),
  useBreakpoints: () => ({ smaller: () => ref(viewport.isMobile) }),
  useMediaQuery: () => ref(viewport.isMobile),
  useElementSize: () => ({
    width: ref(viewport.isMobile ? 358 : 1248),
    height: ref(900),
  }),
}));
beforeEach(() => {
  viewport.isMobile = true;
});
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn() }),
  useMapGetter: () => ref({ isUpdating: false }),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: ref({}),
  }),
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: ref(true) }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-router', () => ({
  useRouter: () => ({ push: vi.fn() }),
  useRoute: () => ({ name: 'contacts_dashboard_index', params: {}, query: {} }),
}));
const contacts = [
  { id: 9, name: 'Ana Contacto' },
  { id: 10, name: 'Luis Contacto' },
];
const mountList = selectedContactIds =>
  mount(ContactsList, {
    props: {
      contacts,
      selectedContactIds,
      state: initialTableState(),
      total: contacts.length,
    },
    global: {
      provide: { store: { getters: {} } },
      stubs: { Avatar: true, ContactName: true, ContactTableLabels: true },
    },
  });

describe('ContactsList shared selection', () => {
  it('shows checkboxes on every card while any contact is selected', () => {
    const wrapper = mountList([9]);
    const cards = wrapper.findAll('[data-compact-card]');
    expect(cards).toHaveLength(2);
    expect(
      cards.map(card => card.get('input[type=checkbox]').element.checked)
    ).toEqual([true, false]);
    wrapper.unmount();
  });
  it('keeps mobile selection available before, during and after hover', async () => {
    const wrapper = mountList([]);
    const cards = wrapper.findAll('[data-compact-card]');
    expect(cards).toHaveLength(2);
    expect(
      cards.map(card => card.get('input[type=checkbox]').element.checked)
    ).toEqual([false, false]);
    await cards[0].trigger('mouseenter');
    expect(cards[0].get('input[type=checkbox]').isVisible()).toBe(true);
    await cards[0].trigger('mouseleave');
    expect(cards[0].get('input[type=checkbox]').isVisible()).toBe(true);
    expect(wrapper.emitted('toggleContact')).toBeUndefined();
    wrapper.unmount();
  });
  it('emits the contact id and checked state from the mobile selector', async () => {
    const wrapper = mountList([]);
    await wrapper
      .get('[data-compact-card] input[type=checkbox]')
      .setValue(true);
    expect(wrapper.emitted('toggleContact')).toEqual([
      [{ id: 9, value: true }],
    ]);
    wrapper.unmount();
  });
  it('keeps the desktop table selection event contract', async () => {
    viewport.isMobile = false;
    const wrapper = mountList([]);
    await wrapper.get('tbody input[type=checkbox]').setValue(true);
    expect(wrapper.emitted('toggleContact')).toEqual([
      [{ id: 9, value: true }],
    ]);
    wrapper.unmount();
  });
});
