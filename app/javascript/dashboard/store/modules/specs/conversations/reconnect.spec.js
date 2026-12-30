import actions from '../../conversations/actions';
import { mutations } from '../../conversations';
import MessageApi from 'dashboard/api/inbox/message';

vi.mock('dashboard/api/inbox/message', () => ({
  default: { getPreviousMessages: vi.fn() },
}));

describe('reconnecting conversation history', () => {
  let state;
  let context;

  beforeEach(() => {
    vi.clearAllMocks();
    state = {
      allConversations: [
        { id: 1, messages: [{ id: 1, created_at: 1 }], unread_count: 250 },
      ],
      syncConversationsMessages: { 1: 1 },
      selectedChatId: 1,
    };
    context = {
      state,
      dispatch: vi.fn(),
      commit: vi.fn((type, data) => mutations[type]?.(state, data)),
    };
  });

  it('recovers 250 messages in pages and preserves the read position', async () => {
    const messages = Array.from({ length: 250 }, (_, index) => ({
      id: index + 2,
      created_at: index + 2,
    }));
    MessageApi.getPreviousMessages
      .mockResolvedValueOnce({
        data: { payload: messages.slice(0, 100), meta: { next_after: 101 } },
      })
      .mockResolvedValueOnce({
        data: { payload: messages.slice(100, 200), meta: { next_after: 201 } },
      })
      .mockResolvedValueOnce({
        data: { payload: messages.slice(200), meta: { next_after: null } },
      });

    await actions.syncActiveConversationMessages(context, {
      conversationId: 1,
    });

    expect(state.allConversations[0].messages).toHaveLength(251);
    expect(
      MessageApi.getPreviousMessages.mock.calls.map(([p]) => p.after)
    ).toEqual([1, 101, 201]);
    expect(state.allConversations[0].unread_count).toBe(250);
    expect(context.dispatch).not.toHaveBeenCalled();
    expect(state.syncConversationsMessages[1]).toBeNull();
  });

  it('continues through a page containing only invisible private notes', async () => {
    MessageApi.getPreviousMessages
      .mockResolvedValueOnce({
        data: { payload: [], meta: { next_after: 101 } },
      })
      .mockResolvedValueOnce({
        data: { payload: [{ id: 102 }], meta: { next_after: null } },
      });

    await actions.syncActiveConversationMessages(context, {
      conversationId: 1,
    });

    expect(state.allConversations[0].messages.map(m => m.id)).toEqual([1, 102]);
  });

  it('merges a socket event received while fetching without duplicates', async () => {
    MessageApi.getPreviousMessages.mockImplementationOnce(async () => {
      state.allConversations[0].messages.push({ id: 2 });
      return {
        data: { payload: [{ id: 2 }, { id: 2 }, { id: 3 }], meta: {} },
      };
    });

    await actions.syncActiveConversationMessages(context, {
      conversationId: 1,
    });

    expect(state.allConversations[0].messages.map(m => m.id)).toEqual([
      1, 2, 3,
    ]);
  });

  it('keeps the completed page cursor when a later request fails', async () => {
    MessageApi.getPreviousMessages
      .mockResolvedValueOnce({
        data: { payload: [{ id: 101 }], meta: { next_after: 101 } },
      })
      .mockRejectedValueOnce(new Error('offline'));

    await actions.syncActiveConversationMessages(context, {
      conversationId: 1,
    });

    expect(state.syncConversationsMessages[1]).toBe(101);
    expect(context.dispatch).not.toHaveBeenCalled();
  });

  it('reloads only this conversation after reaching the page limit', async () => {
    MessageApi.getPreviousMessages.mockImplementation(async ({ after }) => ({
      data: { payload: [], meta: { next_after: after + 100 } },
    }));

    await actions.syncActiveConversationMessages(context, {
      conversationId: 1,
    });

    expect(MessageApi.getPreviousMessages).toHaveBeenCalledTimes(20);
    expect(context.dispatch).toHaveBeenCalledExactlyOnceWith(
      'reloadConversationMessages',
      { conversationId: 1 }
    );
  });

  it('refreshes just the requested message window without changing selection or reading', async () => {
    state.allConversations.push({ id: 2, messages: [{ id: 900 }] });
    MessageApi.getPreviousMessages.mockResolvedValueOnce({
      data: { payload: [{ id: 300 }], meta: {} },
    });

    await actions.reloadConversationMessages(context, { conversationId: 1 });

    expect(MessageApi.getPreviousMessages).toHaveBeenCalledExactlyOnceWith({
      conversationId: 1,
    });
    expect(state.allConversations[0].messages).toEqual([{ id: 300 }]);
    expect(state.allConversations[1].messages).toEqual([{ id: 900 }]);
    expect(state.selectedChatId).toBe(1);
    expect(state.allConversations[0].unread_count).toBe(250);
  });
});
