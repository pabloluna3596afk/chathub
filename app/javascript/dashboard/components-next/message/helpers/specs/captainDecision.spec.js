import {
  hasCaptainDetails,
  withoutDuplicateHandoffs,
} from '../captainDecision';

const note = id => ({
  id,
  private: true,
  sender: { name: 'Howly' },
  contentAttributes: { captainHandoff: {} },
});
const activity = id => ({
  id,
  messageType: 2,
  contentAttributes: {
    activity: {
      type: 'conversation_status_changed',
      status: 'open',
      previousStatus: 'pending',
      source: { type: 'captain', name: 'Howly' },
    },
  },
});
const attending = {
  id: 8,
  contentAttributes: {
    activity: { type: 'conversation_status_changed', status: 'pending' },
  },
};

describe('Captain explanation availability', () => {
  it.each([
    { sender: { type: 'captain_assistant' } },
    { contentAttributes: { captainHandoff: {} } },
    { contentAttributes: { captainFollowup: {} } },
    { contentAttributes: { activity: { source: { type: 'captain' } } } },
    { captainDecisionAvailable: false },
    {},
  ])('does not infer a decision from origin: %j', message => {
    expect(hasCaptainDetails(message)).toBe(false);
  });
  it('accepts only the server availability flag, including non-AI authors', () => {
    expect(hasCaptainDetails({ captainDecisionAvailable: true })).toBe(true);
    expect(hasCaptainDetails({ captainDecisionAvailable: 'true' })).toBe(false);
  });
});

describe('handoff presentation', () => {
  it.each([
    [note(1), activity(2)],
    [activity(2), note(3)],
  ])('keeps the note for either asynchronous order', (...messages) => {
    expect(withoutDuplicateHandoffs(messages)).toEqual(
      messages.filter(m => m.private)
    );
  });
  it('preserves an activity without a visible note', () => {
    expect(withoutDuplicateHandoffs([activity(2)])).toEqual([activity(2)]);
  });
  it('pairs two handoffs independently', () => {
    expect(
      withoutDuplicateHandoffs([
        note(1),
        activity(2),
        attending,
        note(9),
        activity(10),
      ])
    ).toEqual([note(1), attending, note(9)]);
  });
  it('does not pair notes across another status transition', () => {
    const messages = [note(1), attending, activity(10)];
    expect(withoutDuplicateHandoffs(messages)).toEqual(messages);
  });
  it('preserves the next handoff when only the first has a note', () => {
    expect(
      withoutDuplicateHandoffs([note(1), activity(2), activity(3)])
    ).toEqual([note(1), activity(3)]);
  });
  it('preserves activities when the note is deleted', () => {
    const deleted = {
      ...note(1),
      contentAttributes: { captainHandoff: {}, deleted: true },
    };
    expect(withoutDuplicateHandoffs([deleted, activity(2)])).toHaveLength(2);
  });
  it('pairs the handoff after the assistant is renamed', () => {
    const renamed = { ...note(1), sender: { name: 'Howly Actual' } };
    expect(withoutDuplicateHandoffs([renamed, activity(2)])).toEqual([renamed]);
  });
  it('leaves stored messages intact', () => {
    const messages = [note(1), activity(2)];
    withoutDuplicateHandoffs(messages);
    expect(messages).toHaveLength(2);
  });
});
