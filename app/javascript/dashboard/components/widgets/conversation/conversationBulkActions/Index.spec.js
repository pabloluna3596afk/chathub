import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import { createI18n } from 'vue-i18n';
import es from 'dashboard/i18n/locale/es/bulkActions.json';
import conversation from 'dashboard/i18n/locale/es/conversation.json';
import BulkActions from './Index.vue';

const flags = ref({ isUpdating: false });
const results = ref([]);
const bulk = {
  selectedConversations: ref([1, 2]),
  onAssignAgent: vi.fn(),
  onAssignLabels: vi.fn(),
  onRemoveLabels: vi.fn(),
  onAssignContactLabels: vi.fn(),
  onRemoveContactLabels: vi.fn(),
  onAssignTeamsForBulk: vi.fn(),
  onUpdateConversations: vi.fn(),
};
vi.mock('dashboard/composables/chatlist/useBulkActions.js', () => ({
  useBulkActions: () => bulk,
}));
vi.mock('dashboard/composables/store.js', () => ({
  useMapGetter: key => {
    if (key === 'bulkActions/getUIFlags') return flags;
    if (key === 'bulkActions/getResults') return results;
    return ref(id => ({ id, labels: ['vip'] }));
  },
}));

describe('compact conversation bulk toolbar', () => {
  let wrapper;
  beforeEach(() => {
    vi.clearAllMocks();
    flags.value = { isUpdating: false };
    results.value = [];
    wrapper = shallowMount(BulkActions, {
      props: { loadedCount: 24, conversations: [1, 2] },
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'es',
            messages: { es: { ...es, ...conversation } },
          }),
        ],
        stubs: {
          NextButton: false,
          'woot-modal': {
            props: ['show'],
            template: '<div v-if="show"><slot /></div>',
          },
        },
      },
    });
  });
  afterEach(() => wrapper.unmount());

  it('keeps singular/plural counts and selecting loaded or clearing explicit', async () => {
    expect(wrapper.text()).toContain('2 seleccionadas');
    await wrapper.setProps({ conversations: [1] });
    expect(wrapper.text()).toContain('1 seleccionada');
    await wrapper
      .get('button[aria-label="Seleccionar las 24 conversaciones cargadas"]')
      .trigger('click');
    await wrapper.get('button[aria-label="Limpiar"]').trigger('click');
    expect(wrapper.emitted('selectAllConversations')).toEqual([
      [true],
      [false],
    ]);
  });

  it('renders no selection controls or empty section with zero selected', async () => {
    await wrapper.setProps({ conversations: [] });
    expect(wrapper.find('section').exists()).toBe(false);
    expect(wrapper.find('button').exists()).toBe(false);
    expect(wrapper.emitted('selectAllConversations')).toBeUndefined();
  });

  it('keeps finished results visible with zero selected, then removes the empty bar', async () => {
    results.value = [{ id: 1, status: 'updated' }];
    await wrapper.setProps({ conversations: [] });
    expect(wrapper.get('details li').text()).toBe(
      `#1: ${es.BULK_ACTION.RESULT_STATUS.updated}`
    );
    expect(wrapper.find('fieldset').exists()).toBe(false);
    expect(wrapper.find('button').exists()).toBe(false);
    results.value = [];
    await wrapper.vm.$nextTick();
    expect(wrapper.find('section').exists()).toBe(false);
  });

  it('preserves state actions and waits for the custom snooze confirmation', async () => {
    await wrapper
      .get(
        `button[aria-label="${conversation.CONVERSATION.HEADER.RESOLVE_ACTION}"]`
      )
      .trigger('click');
    await wrapper
      .get(
        `button[aria-label="${conversation.CONVERSATION.HEADER.REOPEN_ACTION}"]`
      )
      .trigger('click');
    expect(bulk.onUpdateConversations.mock.calls).toEqual([
      ['resolved', null],
      ['open', null],
    ]);
    await wrapper.get('button[aria-label="Posponer"]').trigger('click');
    expect(bulk.onUpdateConversations).toHaveBeenCalledTimes(2);
    wrapper
      .findComponent({ name: 'CustomSnoozeModal' })
      .vm.$emit('chooseTime', new Date('2027-01-01T12:00:00Z'));
    expect(bulk.onUpdateConversations).toHaveBeenLastCalledWith(
      'snoozed',
      1798804800
    );
  });

  it('retains partial results and disables actions while updating', async () => {
    flags.value = { isUpdating: true };
    results.value = [
      { id: 1, status: 'updated' },
      { id: 2, status: 'failed' },
      { id: 3, status: 'unavailable' },
    ];
    await wrapper.vm.$nextTick();
    expect(wrapper.get('fieldset').element.disabled).toBe(true);
    expect(wrapper.get('button[aria-label="Limpiar"]').element.disabled).toBe(
      true
    );
    expect(wrapper.findAll('details li').map(item => item.text())).toEqual([
      `#1: ${es.BULK_ACTION.RESULT_STATUS.updated}`,
      `#2: ${es.BULK_ACTION.RESULT_STATUS.failed}`,
      `#3: ${es.BULK_ACTION.RESULT_STATUS.unavailable}`,
    ]);
    expect(bulk.selectedConversations.value).toEqual([1, 2]);
  });
});
