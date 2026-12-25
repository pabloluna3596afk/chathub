import {
  findPendingMessageIndex,
  sortComparator,
  applyPageFilters,
  filterByInbox,
  filterByTeam,
  filterByLabel,
  filterByUnattended,
  filterByCaptain,
  getCaptainPhase,
  matchesCaptainTab,
  matchesUnassignedTab,
} from '../../conversations/helpers';

const conversationList = [
  {
    id: 1,
    inbox_id: 2,
    status: 'open',
    meta: {},
    labels: ['sales', 'dev'],
  },
  {
    id: 2,
    inbox_id: 2,
    status: 'open',
    meta: {},
    labels: ['dev'],
  },
  {
    id: 11,
    inbox_id: 3,
    status: 'resolved',
    meta: { team: { id: 5 } },
    labels: [],
  },
  {
    id: 22,
    inbox_id: 4,
    status: 'pending',
    meta: { team: { id: 5 } },
    labels: ['sales'],
  },
];

describe('#findPendingMessageIndex', () => {
  it('returns the correct index of pending message with id', () => {
    const chat = {
      messages: [{ id: 1, status: 'progress' }],
    };
    const message = { echo_id: 1 };
    expect(findPendingMessageIndex(chat, message)).toEqual(0);
  });

  it('returns -1 if pending message with id is not present', () => {
    const chat = {
      messages: [{ id: 1, status: 'progress' }],
    };
    const message = { echo_id: 2 };
    expect(findPendingMessageIndex(chat, message)).toEqual(-1);
  });
});

describe('#applyPageFilters', () => {
  describe('#filter-team', () => {
    it('returns true if conversation has team and team filter is active', () => {
      const filters = {
        status: 'resolved',
        teamId: 5,
      };
      expect(applyPageFilters(conversationList[2], filters)).toEqual(true);
    });
    it('returns true if conversation has no team and team filter is active', () => {
      const filters = {
        status: 'open',
        teamId: 5,
      };
      expect(applyPageFilters(conversationList[0], filters)).toEqual(false);
    });
  });

  describe('#filter-inbox', () => {
    it('returns true if conversation has inbox and inbox filter is active', () => {
      const filters = {
        status: 'pending',
        inboxId: 4,
      };
      expect(applyPageFilters(conversationList[3], filters)).toEqual(true);
    });
    it('returns true if conversation has no inbox and inbox filter is active', () => {
      const filters = {
        status: 'open',
        inboxId: 5,
      };
      expect(applyPageFilters(conversationList[0], filters)).toEqual(false);
    });
  });

  describe('#filter-labels', () => {
    it('returns true if conversation has labels and labels filter is active', () => {
      const filters = {
        status: 'open',
        labels: ['dev'],
      };
      expect(applyPageFilters(conversationList[0], filters)).toEqual(true);
    });
    it('returns true if conversation has no inbox and inbox filter is active', () => {
      const filters = {
        status: 'open',
        labels: ['dev'],
      };
      expect(applyPageFilters(conversationList[2], filters)).toEqual(false);
    });
  });

  describe('#filter-status', () => {
    it('returns true if conversation has status and status filter is active', () => {
      const filters = {
        status: 'open',
      };
      expect(applyPageFilters(conversationList[1], filters)).toEqual(true);
    });
    it('returns true if conversation has status and status filter is all', () => {
      const filters = {
        status: 'all',
      };
      expect(applyPageFilters(conversationList[1], filters)).toEqual(true);
    });
  });
});

describe('#filterByInbox', () => {
  it('returns true if conversation has inbox filter active', () => {
    const inboxId = '1';
    const chatInboxId = 1;
    expect(filterByInbox(true, inboxId, chatInboxId)).toEqual(true);
  });
  it('returns false if inbox filter is not active', () => {
    const inboxId = '1';
    const chatInboxId = 13;
    expect(filterByInbox(true, inboxId, chatInboxId)).toEqual(false);
  });
});

describe('#filterByTeam', () => {
  it('returns true if conversation has team and team filter is active', () => {
    const [teamId, chatTeamId] = ['1', 1];
    expect(filterByTeam(true, teamId, chatTeamId)).toEqual(true);
  });
  it('returns false if team filter is not active', () => {
    const [teamId, chatTeamId] = ['1', 12];
    expect(filterByTeam(true, teamId, chatTeamId)).toEqual(false);
  });
});

describe('#filterByLabel', () => {
  it('returns true if conversation has labels and labels filter is active', () => {
    const labels = ['dev', 'cs'];
    const chatLabels = ['dev', 'cs', 'sales'];
    expect(filterByLabel(true, labels, chatLabels)).toEqual(true);
  });
  it('returns false if conversation has not all labels', () => {
    const labels = ['dev', 'cs', 'sales'];
    const chatLabels = ['cs', 'sales'];
    expect(filterByLabel(true, labels, chatLabels)).toEqual(false);
  });
});

describe('#filterByUnattended', () => {
  it('returns true if conversation type is unattended and has no first reply', () => {
    expect(filterByUnattended(true, 'unattended', undefined)).toEqual(true);
  });
  it('returns false if conversation type is not unattended and has no first reply', () => {
    expect(filterByUnattended(false, 'mentions', undefined)).toEqual(false);
  });
  it('returns true if conversation type is unattended and has first reply', () => {
    expect(filterByUnattended(true, 'mentions', 123)).toEqual(true);
  });
});

describe('#filterByCaptain', () => {
  it('keeps the conversations Captain attends or took part in', () => {
    const attended = { captain_state: 'ai', captain_involved: false };
    const past = { captain_state: null, captain_involved: true };
    const untouched = { captain_state: null, captain_involved: false };

    expect(filterByCaptain(true, 'captain', attended)).toEqual(true);
    expect(filterByCaptain(true, 'captain', past)).toEqual(true);
    expect(filterByCaptain(true, 'captain', untouched)).toEqual(false);
  });
  it('does not filter outside the AI view', () => {
    expect(filterByCaptain(true, 'mention', {})).toEqual(true);
    expect(filterByCaptain(true, undefined, {})).toEqual(true);
  });
  it('never turns a rejected conversation into an accepted one', () => {
    expect(filterByCaptain(false, 'captain', { captain_state: 'ai' })).toEqual(
      false
    );
  });
});

describe('#applyPageFilters in the AI view', () => {
  const aiChat = { id: 1, inbox_id: 1, status: 'pending', captain_state: 'ai' };
  const resolvedChat = {
    id: 2,
    inbox_id: 1,
    status: 'resolved',
    captain_state: null,
    captain_involved: true,
  };
  const matches = (chat, status) =>
    applyPageFilters(chat, { status, conversationType: 'captain' });

  it('keeps every status until one is chosen', () => {
    expect(matches(aiChat, 'all')).toEqual(true);
    expect(matches(resolvedChat, 'all')).toEqual(true);
  });
  it('follows the status filter, reading what Captain attends as open', () => {
    expect(matches(aiChat, 'open')).toEqual(true);
    expect(matches(aiChat, 'pending')).toEqual(false);
    expect(matches(resolvedChat, 'resolved')).toEqual(true);
    expect(matches(resolvedChat, 'open')).toEqual(false);
  });
  it('drops conversations Captain never touched', () => {
    expect(
      matches({ ...resolvedChat, captain_involved: false }, 'all')
    ).toEqual(false);
  });
  it('still respects the inbox filter', () => {
    const filters = {
      status: 'all',
      inboxId: 2,
      conversationType: 'captain',
    };
    expect(applyPageFilters(aiChat, filters)).toEqual(false);
  });
  it('keeps applying the status filter in the other views (Captain attending reads as open, not pending)', () => {
    const filters = { status: 'pending', conversationType: 'unattended' };
    expect(applyPageFilters(aiChat, filters)).toEqual(false);
  });
});

describe('#matchesUnassignedTab', () => {
  it('leaves out conversations the AI is attending', () => {
    const chat = { meta: {}, captain_state: 'ai' };
    expect(matchesUnassignedTab(chat)).toEqual(false);
  });
  it('includes escalated conversations without a human assignee', () => {
    const chat = { meta: {}, captain_state: 'escalated' };
    expect(matchesUnassignedTab(chat)).toEqual(true);
  });
  it('includes plain unassigned conversations', () => {
    expect(matchesUnassignedTab({ meta: {}, captain_state: null })).toEqual(
      true
    );
  });
  it('leaves out conversations with a human assignee', () => {
    const chat = { meta: { assignee: { id: 1 } }, captain_state: null };
    expect(matchesUnassignedTab(chat)).toEqual(false);
  });
});

describe('#applyPageFilters with Captain attending', () => {
  const attended = {
    id: 99,
    status: 'pending',
    display_status: 'open',
    captain_state: 'ai',
    inbox_id: 1,
    meta: {},
    labels: [],
  };

  it('lists it under open and not under pending', () => {
    expect(applyPageFilters(attended, { status: 'open' })).toBe(true);
    expect(applyPageFilters(attended, { status: 'pending' })).toBe(false);
  });
});

describe('last message sorting', () => {
  const chats = [
    { id: 1, last_message_at: null },
    { id: 2, last_message_at: 100.11 },
    { id: 3, last_message_at: 100.11 },
    { id: 4, last_message_at: 100.12 },
    { id: 5 },
  ];

  it.each([
    ['last_message_at_desc', [4, 3, 2, 5, 1]],
    ['last_message_at_asc', [2, 3, 4, 1, 5]],
  ])('uses the database null and tie order for %s', (key, expected) => {
    expect(
      [...chats].sort((a, b) => sortComparator(a, b, key)).map(c => c.id)
    ).toEqual(expected);
  });
});

describe('#matchesCaptainTab', () => {
  const chat = phase => ({ captain_phase: phase, captain_involved: !!phase });

  it('puts each phase in its tab', () => {
    expect(matchesCaptainTab(chat('now'), 'now')).toBe(true);
    expect(matchesCaptainTab(chat('waiting'), 'passed')).toBe(true);
    expect(matchesCaptainTab(chat('taken'), 'passed')).toBe(true);
    expect(
      matchesCaptainTab({ ...chat('finished'), status: 'resolved' }, 'resolved')
    ).toBe(true);
  });
  it('takes a conversation out of Passed when it is resolved and brings it back when reopened', () => {
    const handed = { captain_phase: 'taken', captain_involved: true };

    expect(matchesCaptainTab({ ...handed, status: 'open' }, 'passed')).toBe(
      true
    );
    expect(matchesCaptainTab({ ...handed, status: 'resolved' }, 'passed')).toBe(
      false
    );
    expect(matchesCaptainTab({ ...handed, status: 'resolved' }, 'all')).toBe(
      true
    );
    expect(
      matchesCaptainTab(
        { ...handed, captain_phase: 'closed', status: 'snoozed' },
        'passed'
      )
    ).toBe(true);
    expect(
      matchesCaptainTab(
        { captain_state: 'escalated', status: 'resolved' },
        'passed'
      )
    ).toBe(false);
    expect(
      matchesCaptainTab(
        { captain_phase: 'other', status: 'resolved' },
        'resolved'
      )
    ).toBe(true);
  });
  it('keeps each phase out of the other tabs', () => {
    expect(matchesCaptainTab(chat('now'), 'passed')).toBe(false);
    expect(matchesCaptainTab(chat('taken'), 'resolved')).toBe(false);
    expect(
      matchesCaptainTab({ ...chat('finished'), status: 'resolved' }, 'passed')
    ).toBe(false);
    expect(matchesCaptainTab(chat('other'), 'now')).toBe(false);
  });
  it('lists everything Captain took part in under All, and nothing else', () => {
    ['now', 'waiting', 'taken', 'finished', 'other'].forEach(phase =>
      expect(matchesCaptainTab(chat(phase), 'all')).toBe(true)
    );
    expect(matchesCaptainTab(chat(null), 'all')).toBe(false);
  });
  it('reads the attended state first, and falls back to the older fields', () => {
    expect(
      getCaptainPhase({ captain_state: 'ai', captain_phase: 'other' })
    ).toBe('now');
    expect(getCaptainPhase({ captain_state: 'escalated' })).toBe('waiting');
    expect(getCaptainPhase({ captain_involved: true })).toBe('other');
    expect(getCaptainPhase({})).toBe(null);
  });
  it('is applied with the page filters', () => {
    const waiting = { id: 1, inbox_id: 1, status: 'open', ...chat('waiting') };
    const filters = { status: 'all', conversationType: 'captain' };

    expect(
      applyPageFilters(waiting, { ...filters, captainTab: 'passed' })
    ).toBe(true);
    expect(applyPageFilters(waiting, { ...filters, captainTab: 'now' })).toBe(
      false
    );
  });
});
