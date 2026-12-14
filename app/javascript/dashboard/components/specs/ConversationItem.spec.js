import { shallowMount, flushPromises } from '@vue/test-utils';
import { createRouter, createMemoryHistory } from 'vue-router';
import { createStore } from 'vuex';
import { shallowRef } from 'vue';
import { CONVERSATION_FILE_DROP } from 'dashboard/composables/useConversationFileDrop';
import ConversationItem from '../ConversationItem.vue';

vi.mock('../widgets/conversation/ConversationCard.vue', () => ({
  default: { template: '<div><slot name="actions" /></div>' },
}));
vi.mock(
  'dashboard/components-next/Conversation/ConversationCard/ConversationCardExpanded.vue',
  () => ({ default: { template: '<div><slot name="actions" /></div>' } })
);
vi.mock('../widgets/conversation/contextMenu/Index.vue', () => ({
  default: { template: '<div />' },
}));

describe('ConversationItem navigation', () => {
  let router;
  let store;
  let wrapper;
  let pendingDrop;
  let options;

  beforeEach(async () => {
    router = createRouter({
      history: createMemoryHistory(),
      routes: [
        { path: '/:pathMatch(.*)*', component: { template: '<div />' } },
      ],
    });
    await router.push('/app/accounts/1/dashboard');
    store = createStore({
      state: { selectedChat: {}, activeInbox: 0, selectedIds: [] },
      getters: {
        getSelectedChat: state => state.selectedChat,
        getSelectedInbox: state => state.activeInbox,
        getCurrentAccountId: () => 1,
        'bulkActions/getSelectedConversationIds': state => state.selectedIds,
        'inboxes/getInboxes': () => [],
        'inboxes/getInbox': () => () => ({}),
      },
    });
    pendingDrop = shallowRef(null);
    options = {
      global: {
        plugins: [router, store],
        renderStubDefaultSlot: true,
        stubs: {
          ConversationCard: false,
          ConversationCardExpanded: false,
        },
        provide: {
          ...Object.fromEntries(
            [
              'selectConversation',
              'deSelectConversation',
              'assignAgent',
              'assignTeam',
              'assignLabels',
              'removeLabels',
              'updateConversationStatus',
              'toggleContextMenu',
              'markAsUnread',
              'markAsRead',
              'assignPriority',
              'isConversationSelected',
              'deleteConversation',
            ].map(key => [key, vi.fn(() => false)])
          ),
          [CONVERSATION_FILE_DROP]: { pendingDrop },
        },
      },
    };
  });

  afterEach(() => wrapper?.unmount());

  it.each([
    ['open', 'resolved', false],
    ['resolved', 'open', false],
    ['open', 'resolved', true],
    ['resolved', 'open', true],
  ])(
    'updates a %s row to %s (expanded: %s) without navigating',
    async (status, nextStatus, showExpanded) => {
      wrapper = shallowMount(ConversationItem, {
        ...options,
        props: { source: { id: 42, status }, showExpanded },
      });
      wrapper
        .findComponent({ name: 'ConversationRowActions' })
        .vm.$emit('status');
      await flushPromises();
      expect(
        options.global.provide.updateConversationStatus
      ).toHaveBeenCalledWith(42, nextStatus, null);
      expect(router.currentRoute.value.path).toBe('/app/accounts/1/dashboard');
    }
  );

  it('disables row actions while preserving a bulk selection', async () => {
    store.state.selectedIds = [10];
    wrapper = shallowMount(ConversationItem, {
      ...options,
      props: { source: { id: 42, status: 'open' } },
    });
    expect(
      wrapper
        .findComponent({ name: 'ConversationRowActions' })
        .props('disabled')
    ).toBe(true);
    await wrapper
      .findComponent({ name: 'ConversationCard' })
      .trigger('contextmenu');
    expect(options.global.provide.toggleContextMenu).not.toHaveBeenCalled();
    expect(store.state.selectedIds).toEqual([10]);
  });

  it.each([false, true])(
    'opens the row when a late selection belongs to a hidden thread (expanded: %s)',
    async showExpanded => {
      wrapper = shallowMount(ConversationItem, {
        ...options,
        props: { source: { id: 42 }, showExpanded },
      });
      store.state.selectedChat = { id: 42 };

      await wrapper
        .findComponent({
          name: showExpanded ? 'ConversationCardExpanded' : 'ConversationCard',
        })
        .trigger('click');
      await flushPromises();

      expect(router.currentRoute.value.path).toBe(
        '/app/accounts/1/conversations/42'
      );
    }
  );

  it('opens a stale selected row when files are dropped on it', async () => {
    wrapper = shallowMount(ConversationItem, {
      ...options,
      props: { source: { id: 42 }, showExpanded: true },
    });
    store.state.selectedChat = { id: 42 };
    const file = new File(['demo'], 'cotizacion.txt');

    await wrapper.trigger('drop', {
      dataTransfer: { types: ['Files'], files: [file] },
    });
    await flushPromises();

    expect(router.currentRoute.value.path).toBe(
      '/app/accounts/1/conversations/42'
    );
    expect(pendingDrop.value).toEqual({ conversationId: 42, files: [file] });
  });

  it.each([
    [{ label: 'ventas' }, '/app/accounts/1/label/ventas/conversations/42'],
    [{ teamId: 3 }, '/app/accounts/1/team/3/conversations/42'],
    [{ foldersId: 7 }, '/app/accounts/1/custom_view/7/conversations/42'],
    [
      { conversationType: 'mention' },
      '/app/accounts/1/mentions/conversations/42',
    ],
  ])('preserves the list scope %o', async (props, path) => {
    wrapper = shallowMount(ConversationItem, {
      ...options,
      props: { source: { id: 42 }, ...props },
    });
    store.state.selectedChat = { id: 42 };

    await wrapper.findComponent({ name: 'ConversationCard' }).trigger('click');
    await flushPromises();

    expect(router.currentRoute.value.path).toBe(path);
  });

  it('keeps files dropped onto the conversation already open in the route', async () => {
    await router.push('/app/accounts/1/conversations/42');
    store.state.selectedChat = { id: 42 };
    wrapper = shallowMount(ConversationItem, {
      ...options,
      props: { source: { id: 42 } },
    });
    const file = new File(['demo'], 'cotizacion.txt');

    await wrapper.trigger('drop', {
      dataTransfer: { types: ['Files'], files: [file] },
    });
    await flushPromises();

    expect(pendingDrop.value).toEqual({ conversationId: 42, files: [file] });
  });

  it('keeps an already open conversation on the same route', async () => {
    await router.push('/app/accounts/1/conversations/42');
    store.state.selectedChat = { id: 42 };
    wrapper = shallowMount(ConversationItem, {
      ...options,
      props: { source: { id: 42 } },
    });

    await wrapper.findComponent({ name: 'ConversationCard' }).trigger('click');
    await flushPromises();

    expect(router.currentRoute.value.path).toBe(
      '/app/accounts/1/conversations/42'
    );
    expect(pendingDrop.value).toBeNull();
  });

  it.each(['ctrlKey', 'metaKey'])(
    'keeps %s clicks in a new tab',
    async modifier => {
      window.chatwootConfig = { hostURL: 'http://localhost:3208' };
      const open = vi.spyOn(window, 'open').mockImplementation(() => {});
      wrapper = shallowMount(ConversationItem, {
        ...options,
        props: { source: { id: 42 } },
      });
      store.state.selectedChat = { id: 42 };

      await wrapper
        .findComponent({ name: 'ConversationCard' })
        .trigger('click', {
          [modifier]: true,
        });
      await flushPromises();

      expect(open).toHaveBeenCalledWith(
        'http://localhost:3208/app/accounts/1/conversations/42',
        '_blank',
        'noopener,noreferrer'
      );
      expect(router.currentRoute.value.path).toBe('/app/accounts/1/dashboard');
      open.mockRestore();
    }
  );
});
