import { ref } from 'vue';
import { flushPromises, shallowMount } from '@vue/test-utils';
import InboxList from '../InboxList.vue';

const mocks = vi.hoisted(() => ({
  push: vi.fn(),
  dispatch: vi.fn(),
  openSalePanel: vi.fn(),
  records: [],
}));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => ({ params: {}, name: 'inbox_view' }),
  useRouter: () => ({ push: mocks.push, replace: vi.fn() }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: mocks.dispatch }),
  useMapGetter: getter =>
    ({
      'notifications/getMeta': ref({ unreadCount: 1, count: 1 }),
      'notifications/getUIFlags': ref({ isAllNotificationsLoaded: true }),
      'notifications/getFilteredNotificationsV4': ref(() => mocks.records),
      'inboxes/getInboxById': ref(() => ({})),
    })[getter],
}));
vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
  useTrack: vi.fn(),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: ref({}),
    openSalePanel: mocks.openSalePanel,
  }),
}));

const open = async item => {
  mocks.records = [{ id: 1, notificationType: 'opportunity_stale', ...item }];
  const wrapper = shallowMount(InboxList, {
    global: { mocks: { $t: key => key }, stubs: { RouterView: true } },
  });
  wrapper.findComponent({ name: 'InboxCard' }).vm.$emit('click');
  await flushPromises();
  wrapper.unmount();
};

describe('InboxList stale sale alerts', () => {
  beforeEach(() => vi.clearAllMocks());

  it('opens the conversation with the sale panel visible', async () => {
    await open({
      primaryActorType: 'Conversation',
      primaryActorId: 90,
      primaryActor: { id: 12, inboxId: 3 },
    });
    expect(mocks.openSalePanel).toHaveBeenCalledOnce();
    expect(mocks.push).toHaveBeenCalledWith({
      name: 'inbox_view_conversation',
      params: { inboxId: 3, type: 'conversation', id: 12 },
    });
  });

  it('opens Sales, and marks only that alert as read, without conversation', async () => {
    await open({
      primaryActorType: 'Opportunity',
      primaryActorId: 90,
      primaryActor: { id: null, inboxId: null },
    });
    expect(mocks.openSalePanel).not.toHaveBeenCalled();
    expect(mocks.dispatch).toHaveBeenCalledWith(
      'notifications/read',
      expect.objectContaining({
        primaryActorType: 'Opportunity',
        primaryActorId: 90,
      })
    );
    expect(mocks.push).toHaveBeenCalledWith({
      name: 'sales_dashboard_index',
      query: { opportunity: 90 },
    });
  });
});
