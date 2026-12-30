import conversations from '../index';
import types from '../../../mutation-types';

const update = conversations.mutations[types.UPDATE_MESSAGE_REACTION];
const reaction = version => ({
  id: 4,
  conversation_id: 1,
  content_attributes: { whatsapp_reaction_version: version },
  whatsapp_reaction: { emoji: '👍', timestamp: 100 },
});

describe('reaction updates', () => {
  it('updates the bubble and list without changing unread count, timestamps or status', () => {
    const chat = {
      id: 1,
      messages: [{ id: 4 }],
      unread_count: 3,
      timestamp: 50,
      status: 'resolved',
    };
    update({ allConversations: [chat] }, reaction(2));
    expect(chat.messages).toHaveLength(1);
    expect(chat.whatsapp_reaction.emoji).toBe('👍');
    expect([chat.unread_count, chat.timestamp, chat.status]).toEqual([
      3,
      50,
      'resolved',
    ]);
  });

  it('does not insert an old message outside the loaded history', () => {
    const chat = { id: 1, messages: [{ id: 10 }], unread_count: 0 };
    update({ allConversations: [chat] }, reaction(2));
    expect(chat.messages.map(m => m.id)).toEqual([10]);
    expect(chat.unread_count).toBe(0);
  });

  it('ignores an older websocket update', () => {
    const chat = { id: 1, messages: [reaction(3)] };
    update({ allConversations: [chat] }, reaction(2));
    expect(chat.messages[0].content_attributes.whatsapp_reaction_version).toBe(
      3
    );
  });
});
