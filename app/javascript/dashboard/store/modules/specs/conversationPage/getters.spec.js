import { getters, mutations } from '../../conversationPage';
import types from '../../../mutation-types';

describe('#getters', () => {
  it('getCurrentPage', () => {
    const state = {
      currentPage: {
        me: 1,
        unassigned: 2,
        all: 3,
      },
    };
    expect(getters.getCurrentPage(state)).toHaveProperty('me');
    expect(getters.getCurrentPage(state)).toHaveProperty('unassigned');
    expect(getters.getCurrentPage(state)).toHaveProperty('all');
  });

  it('getCurrentPageFilter', () => {
    const state = {
      currentPage: {
        me: 1,
        unassigned: 2,
        all: 3,
      },
    };
    expect(getters.getCurrentPageFilter(state)('me')).toEqual(1);
    expect(getters.getCurrentPageFilter(state)('unassigned')).toEqual(2);
    expect(getters.getCurrentPageFilter(state)('all')).toEqual(3);
  });

  it('getHasEndReached', () => {
    const state = {
      hasEndReached: {
        me: false,
        unassigned: true,
        all: false,
      },
    };
    expect(getters.getHasEndReached(state)('me')).toEqual(false);
    expect(getters.getHasEndReached(state)('unassigned')).toEqual(true);
    expect(getters.getHasEndReached(state)('all')).toEqual(false);
  });
});

describe('the Captain view pages', () => {
  const freshState = () => ({ currentPage: {}, hasEndReached: {} });

  it('never answers NaN for a tab nobody has loaded yet', () => {
    const state = freshState();

    expect(getters.getCurrentPageFilter(state)('captain_passed') + 1).toBe(1);
    expect(getters.getHasEndReached(state)('captain_passed')).toBe(false);
  });

  it('counts pages 1, 2, 3 for each tab on its own and marks the end of one tab only', () => {
    const state = freshState();
    ['captain_passed', 'captain_now'].forEach(filter => {
      [1, 2, 3].forEach(page =>
        mutations[types.SET_CURRENT_PAGE](state, { filter, page })
      );
    });
    mutations[types.SET_CURRENT_PAGE](state, {
      filter: 'captain_now',
      page: 4,
    });
    mutations[types.SET_CONVERSATION_END_REACHED](state, {
      filter: 'captain_now',
    });

    expect(getters.getCurrentPageFilter(state)('captain_passed')).toBe(3);
    expect(getters.getCurrentPageFilter(state)('captain_now')).toBe(4);
    expect(getters.getHasEndReached(state)('captain_now')).toBe(true);
    expect(getters.getHasEndReached(state)('captain_passed')).toBe(false);
  });

  it('starts every tab again from the first page on reset', () => {
    const state = freshState();
    mutations[types.SET_CURRENT_PAGE](state, {
      filter: 'captain_resolved',
      page: 5,
    });
    mutations[types.SET_CONVERSATION_END_REACHED](state, {
      filter: 'captain_resolved',
    });
    mutations[types.CLEAR_CONVERSATION_PAGE](state);

    [
      'captain_passed',
      'captain_now',
      'captain_resolved',
      'captain_all',
    ].forEach(key => {
      expect(state.currentPage[key]).toBe(0);
      expect(state.hasEndReached[key]).toBe(false);
    });
  });
});
