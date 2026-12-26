import * as types from '../mutation-types';

// The Captain view keeps one page counter per tab (captain_passed, captain_now,
// captain_resolved, captain_all), apart from the assignee tabs.
export const CAPTAIN_PAGE_KEYS = [
  'captain_passed',
  'captain_now',
  'captain_resolved',
  'captain_all',
];

const buildCurrentPage = () => ({
  me: 0,
  unassigned: 0,
  all: 0,
  appliedFilters: 0,
  ...Object.fromEntries(CAPTAIN_PAGE_KEYS.map(key => [key, 0])),
});

const buildHasEndReached = () => ({
  me: false,
  unassigned: false,
  all: false,
  appliedFilters: false,
  ...Object.fromEntries(CAPTAIN_PAGE_KEYS.map(key => [key, false])),
});

const state = {
  currentPage: buildCurrentPage(),
  hasEndReached: buildHasEndReached(),
};

export const getters = {
  getHasEndReached: $state => filter => {
    return !!$state.hasEndReached[filter];
  },
  getCurrentPageFilter: $state => filter => {
    return $state.currentPage[filter] || 0;
  },
  getCurrentPage: $state => {
    return $state.currentPage;
  },
};

export const actions = {
  setCurrentPage({ commit }, { filter, page }) {
    commit(types.default.SET_CURRENT_PAGE, { filter, page });
  },
  setEndReached({ commit }, { filter }) {
    commit(types.default.SET_CONVERSATION_END_REACHED, { filter });
  },
  reset({ commit }) {
    commit(types.default.CLEAR_CONVERSATION_PAGE);
  },
};

export const mutations = {
  [types.default.SET_CURRENT_PAGE]: ($state, { filter, page }) => {
    $state.currentPage = {
      ...$state.currentPage,
      [filter]: page,
    };
  },
  [types.default.SET_CONVERSATION_END_REACHED]: ($state, { filter }) => {
    if (filter === 'all') {
      $state.hasEndReached = {
        ...$state.hasEndReached,
        unassigned: true,
        me: true,
      };
    }
    $state.hasEndReached = {
      ...$state.hasEndReached,
      [filter]: true,
    };
  },
  [types.default.CLEAR_CONVERSATION_PAGE]: $state => {
    $state.currentPage = buildCurrentPage();
    $state.hasEndReached = buildHasEndReached();
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
