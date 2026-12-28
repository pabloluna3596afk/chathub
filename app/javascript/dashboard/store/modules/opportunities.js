import camelcaseKeys from 'camelcase-keys';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import {
  compareOpportunities,
  movedOpportunity,
} from 'dashboard/helper/opportunityOrder';
import SalesPipelineAPI from '../../api/salesPipeline';
import PipelineStagesAPI from '../../api/pipelineStages';
import OpportunityLostReasonsAPI from '../../api/opportunityLostReasons';
import OpportunitiesAPI from '../../api/opportunities';

const BOARD_PAGE_SIZE = 25;
const CLOSED_BOARD_WINDOW_SECONDS = 30 * 24 * 60 * 60;
const columnRequests = new Map();

const SET_ACCOUNT = 'SET_OPPORTUNITIES_ACCOUNT';
const SET_UI_FLAGS = 'SET_OPPORTUNITIES_UI_FLAGS';
const SET_PIPELINE = 'SET_OPPORTUNITIES_PIPELINE';
const SET_STAGES = 'SET_OPPORTUNITIES_STAGES';
const SET_LOST_REASONS = 'SET_OPPORTUNITIES_LOST_REASONS';
const SET_LIST = 'SET_OPPORTUNITIES_LIST';
const SET_BOARD = 'SET_OPPORTUNITIES_BOARD';
const SET_RECORD = 'SET_OPPORTUNITIES_RECORD';
const MOVE_BOARD_RECORD = 'MOVE_BOARD_OPPORTUNITY';
const PATCH_BOARD_COLUMN = 'PATCH_OPPORTUNITIES_BOARD_COLUMN';
const DELETE_RECORD = 'DELETE_OPPORTUNITIES_RECORD';
const CLEAR_SALES = 'CLEAR_OPPORTUNITIES_SALES';
const SET_SELECTED = 'SET_OPPORTUNITIES_SELECTED';
const SET_LIST_QUERY = 'SET_OPPORTUNITIES_LIST_QUERY';
const SET_BOARD_QUERY = 'SET_OPPORTUNITIES_BOARD_QUERY';
const SET_CONVERSATION_RECORD = 'SET_OPPORTUNITY_CONVERSATION_RECORD';
const SET_CURRENT_CONTACT = 'SET_OPPORTUNITIES_CURRENT_CONTACT';
const requests = {
  pipeline: null,
  list: null,
  board: null,
  contact: null,
  record: null,
  stages: null,
  reasons: null,
};
const requestSequences = {
  pipeline: 0,
  list: 0,
  board: 0,
  contact: 0,
  record: 0,
  reasons: 0,
  stages: 0,
};
let mutationSequence = 0;
// Every message in the account announces its sale. The screen reloads once and
// gathers what arrives meanwhile, so a busy account cannot flood the server or
// cancel its own reload over and over.
const CABLE_REFRESH_GAP = 1000;
const newCableRefresh = () => ({ running: false, again: false, timer: null });
let cableRefresh = newCableRefresh();
const resetCableRefresh = () => {
  clearTimeout(cableRefresh.timer);
  cableRefresh = newCableRefresh();
};
const nextRequest = key => {
  requestSequences[key] += 1;
  return requestSequences[key];
};

const cancelRequest = key => {
  requests[key]?.abort();
  requests[key] = null;
};

export const state = {
  accountId: null,
  activated: false,
  pipelineLoaded: false,
  stages: [],
  lostReasons: [],
  settings: {},
  byId: {},
  list: [],
  board: [],
  meta: { count: 0, currentPage: 1 },
  selected: null,
  conversationRecord: null,
  listQuery: {},
  boardQuery: {},
  uiFlags: {
    isFetchingPipeline: false,
    isFetchingList: false,
    isFetchingBoard: false,
    isFetchingRecord: false,
    isMutating: false,
    error: null,
    conversationError: null,
  },
};

export const getters = {
  getStages: moduleState => moduleState.stages,
  getLostReasons: moduleState => moduleState.lostReasons,
  getSettings: moduleState => moduleState.settings,
  isActivated: moduleState => moduleState.activated,
  getById: moduleState => id => moduleState.byId[Number(id)] || null,
  getList: moduleState => moduleState.list.map(id => moduleState.byId[id]),
  getBoard: moduleState => moduleState.board,
  getSelected: moduleState => moduleState.selected,
  getConversationOpportunity: moduleState =>
    moduleState.conversationRecord?.contact?.id === moduleState.currentContactId
      ? moduleState.conversationRecord
      : null,
  getMeta: moduleState => moduleState.meta,
  getUIFlags: moduleState => moduleState.uiFlags,
};

// The sale was deleted, or this person can no longer see it.
const isGone = error => [403, 404].includes(error?.response?.status);
const camel = data => camelcaseKeys(data, { deep: true });
const opportunityData = response => response?.data;
const upsertRecord = (moduleState, record) => {
  const existing = moduleState.byId[Number(record.id)];
  const nextRecord = {
    ...existing,
    ...record,
    ...(record.stageChanges ? {} : { stageChanges: existing?.stageChanges }),
  };
  moduleState.byId[Number(record.id)] = nextRecord;
  if (moduleState.selected?.id === Number(record.id)) {
    moduleState.selected = nextRecord;
  }
  if (moduleState.conversationRecord?.id === Number(record.id)) {
    moduleState.conversationRecord = nextRecord;
  }
};

const readColumnPages = async (column, params, signal, targetSize) => {
  let nextPage = column.nextPage;
  let opportunities = [...column.opportunities];
  let hasMore = column.count > opportunities.length;
  while (hasMore && opportunities.length < targetSize) {
    // Index pages depend on the prior page; closed rows may be interleaved by activity.
    // eslint-disable-next-line no-await-in-loop
    const { data } = await OpportunitiesAPI.getTasks(
      {
        ...params,
        stage_id: column.id,
        status: column.kind === 'open' ? 'open' : column.kind,
        page: nextPage,
      },
      { signal }
    );
    const result = camel(data);
    const ids = new Set(opportunities.map(row => row.id));
    opportunities = [
      ...opportunities,
      ...result.payload.filter(
        row =>
          !ids.has(row.id) &&
          (column.kind === 'open' || row.closedAt >= column.closedSince)
      ),
    ];
    hasMore = nextPage * BOARD_PAGE_SIZE < result.meta.count;
    nextPage += 1;
  }
  return { opportunities, nextPage, hasMore };
};

export const mutations = {
  [SET_ACCOUNT](moduleState, accountId) {
    Object.assign(moduleState, {
      accountId: accountId ? Number(accountId) : null,
      activated: false,
      pipelineLoaded: false,
      stages: [],
      lostReasons: [],
      settings: {},
      byId: {},
      list: [],
      board: [],
      meta: { count: 0, currentPage: 1 },
      selected: null,
      conversationRecord: null,
      listQuery: {},
      boardQuery: {},
      currentContactId: null,
      uiFlags: {
        isFetchingPipeline: false,
        isFetchingList: false,
        isFetchingBoard: false,
        isFetchingRecord: false,
        isMutating: false,
        error: null,
        conversationError: null,
      },
    });
  },
  [SET_UI_FLAGS](moduleState, flags) {
    moduleState.uiFlags = { ...moduleState.uiFlags, ...flags };
  },
  [SET_PIPELINE](moduleState, payload) {
    moduleState.pipelineLoaded = true;
    moduleState.activated = payload.activated;
    moduleState.stages = payload.stages || [];
    moduleState.lostReasons = payload.lostReasons || [];
    moduleState.settings = payload.settings || {};
  },
  [SET_STAGES](moduleState, stages) {
    moduleState.stages = stages;
  },
  [SET_LOST_REASONS](moduleState, lostReasons) {
    moduleState.lostReasons = lostReasons;
  },
  [SET_LIST](moduleState, { payload, meta, append }) {
    payload.forEach(record => upsertRecord(moduleState, record));
    const ids = payload.map(row => Number(row.id));
    moduleState.list = append
      ? [...new Set([...moduleState.list, ...ids])]
      : ids;
    moduleState.meta = meta;
  },
  [SET_BOARD](moduleState, columns) {
    const boardIds = new Set(
      columns.flatMap(column => column.opportunities.map(row => Number(row.id)))
    );
    // The open panel can show a sale the board does not list: filtered out or
    // beyond the loaded cards.
    const keptIds = new Set([
      ...boardIds,
      ...moduleState.list,
      moduleState.selected?.id,
      moduleState.conversationRecord?.id,
    ]);
    moduleState.byId = Object.fromEntries(
      Object.entries(moduleState.byId).filter(([id]) => keptIds.has(Number(id)))
    );
    columns.forEach(column => {
      column.opportunities.forEach(row => {
        upsertRecord(moduleState, row);
      });
    });
    moduleState.board = columns;
  },
  [PATCH_BOARD_COLUMN](moduleState, { id, attributes }) {
    attributes.opportunities?.forEach(record =>
      upsertRecord(moduleState, record)
    );
    moduleState.board = moduleState.board.map(column =>
      column.id === id ? { ...column, ...attributes } : column
    );
  },
  [MOVE_BOARD_RECORD](moduleState, { record, targetStage }) {
    moduleState.board = moduleState.board.map(column => {
      if (column.id === record.stage.id)
        return {
          ...column,
          count: column.count - 1,
          amountTotal: (
            Number(column.amountTotal) - Number(record.amount)
          ).toFixed(2),
          opportunities: column.opportunities.filter(
            item => item.id !== record.id
          ),
        };
      if (column.id === targetStage.id)
        return {
          ...column,
          count: column.count + 1,
          amountTotal: (
            Number(column.amountTotal) + Number(record.amount)
          ).toFixed(2),
          opportunities: [
            movedOpportunity(record, targetStage),
            ...column.opportunities,
          ].sort(compareOpportunities(moduleState.boardQuery.sort)),
        };
      return column;
    });
  },
  [SET_RECORD](moduleState, record) {
    upsertRecord(moduleState, record);
    const next = moduleState.byId[Number(record.id)];
    moduleState.board = moduleState.board.map(column => ({
      ...column,
      opportunities: column.opportunities
        .map(item => (item.id === next.id ? next : item))
        .sort(compareOpportunities(moduleState.boardQuery.sort)),
    }));
    moduleState.list.sort((a, b) =>
      compareOpportunities(moduleState.listQuery.sort)(
        moduleState.byId[a],
        moduleState.byId[b]
      )
    );
  },
  PATCH_OPPORTUNITY(moduleState, record) {
    upsertRecord(moduleState, record);
    moduleState.board = moduleState.board.map(column => ({
      ...column,
      opportunities: column.opportunities.map(item =>
        item.id === record.id ? { ...item, ...record } : item
      ),
    }));
  },
  [DELETE_RECORD](moduleState, id) {
    const numericId = Number(id);
    const { [numericId]: _removed, ...remaining } = moduleState.byId;
    moduleState.byId = remaining;
    moduleState.list = moduleState.list.filter(item => item !== numericId);
    moduleState.board = moduleState.board.map(column => ({
      ...column,
      opportunities: column.opportunities.filter(
        item => Number(item.id) !== numericId
      ),
    }));
    if (moduleState.selected?.id === numericId) moduleState.selected = null;
    if (moduleState.conversationRecord?.id === numericId) {
      moduleState.conversationRecord = null;
    }
  },
  // The person can no longer read any sale of the account.
  [CLEAR_SALES](moduleState) {
    Object.assign(moduleState, {
      byId: {},
      list: [],
      board: [],
      meta: { count: 0, currentPage: 1 },
      selected: null,
      conversationRecord: null,
    });
  },
  [SET_SELECTED](moduleState, record) {
    moduleState.selected = record;
    if (record) moduleState.byId = { ...moduleState.byId, [record.id]: record };
  },
  [SET_LIST_QUERY](moduleState, query) {
    moduleState.listQuery = query;
  },
  [SET_BOARD_QUERY](moduleState, query) {
    moduleState.boardQuery = query;
  },
  [SET_CONVERSATION_RECORD](moduleState, record) {
    moduleState.conversationRecord = record;
  },
  [SET_CURRENT_CONTACT](moduleState, contactId) {
    moduleState.currentContactId = contactId;
  },
};

export const actions = {
  setAccount({ commit, state: moduleState }, accountId) {
    const id = accountId ? Number(accountId) : null;
    if (moduleState.accountId !== id) {
      columnRequests.forEach(request => request.abort());
      columnRequests.clear();
      Object.keys(requestSequences).forEach(key => {
        requestSequences[key] += 1;
      });
      Object.keys(requests).forEach(cancelRequest);
      mutationSequence += 1;
      resetCableRefresh();
      commit(SET_ACCOUNT, id);
    }
  },
  async fetchPipeline({ state: moduleState, commit }, { accountId }) {
    const expectedAccountId = Number(accountId);
    cancelRequest('pipeline');
    const controller = new AbortController();
    requests.pipeline = controller;
    const requestId = nextRequest('pipeline');
    commit(SET_UI_FLAGS, { isFetchingPipeline: true, error: null });
    try {
      const { data } = await SalesPipelineAPI.get({
        signal: controller.signal,
      });
      if (
        moduleState.accountId !== expectedAccountId ||
        requestId !== requestSequences.pipeline
      )
        return null;
      commit(SET_PIPELINE, camel(data));
      return data;
    } catch (error) {
      if (error?.code === 'ERR_CANCELED' || error?.name === 'AbortError') {
        return null;
      }
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.pipeline
      ) {
        if (isGone(error)) commit(CLEAR_SALES);
        commit(SET_UI_FLAGS, { error });
      }
      throw error;
    } finally {
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.pipeline
      ) {
        commit(SET_UI_FLAGS, { isFetchingPipeline: false });
      }
      if (requests.pipeline === controller) requests.pipeline = null;
    }
  },
  async fetchContactOpportunity(
    { state: moduleState, commit },
    { accountId, contactId }
  ) {
    const expectedAccountId = Number(accountId);
    cancelRequest('contact');
    const controller = new AbortController();
    const requestId = nextRequest('contact');
    let detailId = null;
    const visibleIds = new Set();
    requests.contact = controller;
    commit(SET_CURRENT_CONTACT, Number(contactId));
    commit(SET_UI_FLAGS, { isFetchingRecord: true, conversationError: null });
    if (moduleState.conversationRecord?.contact?.id !== Number(contactId)) {
      commit(SET_CONVERSATION_RECORD, null);
    }
    try {
      const { data } = await OpportunitiesAPI.getByContact(
        contactId,
        { status: 'open' },
        { signal: controller.signal }
      );
      if (
        moduleState.accountId !== expectedAccountId ||
        requestId !== requestSequences.contact
      )
        return null;
      const result = camel(data);
      let record = result.payload[0] || null;
      result.payload.forEach(item => visibleIds.add(item.id));
      if (!record) {
        // Index order follows conversation activity, not closure time. Read all
        // contact pages before choosing the last closed sale.
        let page = 1;
        let received = 0;
        let count;
        do {
          // Each page depends on the previous response and shares cancellation.
          // eslint-disable-next-line no-await-in-loop
          const { data: history } = await OpportunitiesAPI.getByContact(
            contactId,
            { page },
            { signal: controller.signal }
          );
          if (
            moduleState.accountId !== expectedAccountId ||
            requestId !== requestSequences.contact
          )
            return null;
          const closed = camel(history);
          closed.payload.forEach(item => visibleIds.add(item.id));
          record =
            [...closed.payload, ...(record ? [record] : [])]
              .filter(item => item.status !== 'open')
              .sort((a, b) => b.closedAt - a.closedAt || b.id - a.id)[0] ||
            null;
          received += closed.payload.length;
          count = closed.meta.count;
          page += 1;
        } while (received < count);
      }
      if (record) {
        detailId = record.id;
        visibleIds.add(record.id);
        const { data: detail } = await OpportunitiesAPI.show(record.id, {
          signal: controller.signal,
        });
        if (
          moduleState.accountId !== expectedAccountId ||
          requestId !== requestSequences.contact
        )
          return null;
        record = camel(opportunityData({ data: detail }));
      }
      const previous = moduleState.conversationRecord;
      // The whole history was read and the previous sale is not in it.
      if (previous && !result.payload.length && !visibleIds.has(previous.id))
        commit(DELETE_RECORD, previous.id);
      if (record) commit(SET_RECORD, record);
      commit(SET_CONVERSATION_RECORD, record);
      return record;
    } catch (error) {
      if (error?.code === 'ERR_CANCELED' || error?.name === 'AbortError') {
        return null;
      }
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.contact
      ) {
        if (isGone(error)) {
          // The refused sale goes away, and so does the one on screen unless
          // the list has just confirmed that the person can still see it.
          if (detailId) commit(DELETE_RECORD, detailId);
          const shownId = moduleState.conversationRecord?.id;
          if (shownId && !visibleIds.has(shownId))
            commit(DELETE_RECORD, shownId);
          return null;
        }
        commit(SET_UI_FLAGS, { conversationError: error });
      }
      throw error;
    } finally {
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.contact
      ) {
        commit(SET_UI_FLAGS, { isFetchingRecord: false });
      }
      if (requests.contact === controller) requests.contact = null;
    }
  },
  async activate({ dispatch, state: moduleState }, { accountId, payload }) {
    const generation = mutationSequence;
    try {
      await SalesPipelineAPI.activate(payload);
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        generation !== mutationSequence
      )
        return null;
      throw error;
    }
    if (
      moduleState.accountId !== Number(accountId) ||
      generation !== mutationSequence
    )
      return null;
    return Promise.all([
      dispatch('fetchPipeline', { accountId }),
      dispatch('fetchStages', { accountId }),
      dispatch('fetchLostReasons', { accountId }),
    ]);
  },
  async updateSettings(
    { dispatch, state: moduleState },
    { accountId, payload }
  ) {
    const generation = mutationSequence;
    try {
      await SalesPipelineAPI.update({ settings: payload });
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        generation !== mutationSequence
      )
        return null;
      throw error;
    }
    if (
      moduleState.accountId !== Number(accountId) ||
      generation !== mutationSequence
    )
      return null;
    return dispatch('fetchPipeline', { accountId });
  },
  async fetchStages({ state: moduleState, commit }, { accountId }) {
    const expectedAccountId = Number(accountId);
    cancelRequest('stages');
    const controller = new AbortController();
    requests.stages = controller;
    const requestId = nextRequest('stages');
    try {
      const { data } = await PipelineStagesAPI.list({
        signal: controller.signal,
      });
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.stages
      ) {
        commit(SET_STAGES, camel(data));
      }
      return data;
    } catch (error) {
      if (
        error?.code === 'ERR_CANCELED' ||
        moduleState.accountId !== expectedAccountId
      ) {
        return null;
      }
      throw error;
    } finally {
      if (requests.stages === controller) requests.stages = null;
    }
  },
  async createStage({ dispatch, state: moduleState }, { accountId, payload }) {
    const generation = mutationSequence;
    try {
      await PipelineStagesAPI.create(payload);
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        generation !== mutationSequence
      )
        return null;
      throw error;
    }
    if (
      moduleState.accountId !== Number(accountId) ||
      generation !== mutationSequence
    )
      return null;
    return Promise.all([
      dispatch('fetchPipeline', { accountId }),
      dispatch('fetchStages', { accountId }),
    ]);
  },
  async updateStage(
    { dispatch, state: moduleState },
    { accountId, id, payload }
  ) {
    const generation = mutationSequence;
    try {
      await PipelineStagesAPI.update(id, payload);
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        generation !== mutationSequence
      )
        return null;
      throw error;
    }
    if (
      moduleState.accountId !== Number(accountId) ||
      generation !== mutationSequence
    )
      return null;
    return Promise.all([
      dispatch('fetchPipeline', { accountId }),
      dispatch('fetchStages', { accountId }),
    ]);
  },
  async deleteStage(
    { dispatch, state: moduleState },
    { accountId, id, moveToStageId }
  ) {
    const generation = mutationSequence;
    try {
      await PipelineStagesAPI.remove(id, { move_to_stage_id: moveToStageId });
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        generation !== mutationSequence
      )
        return null;
      throw error;
    }
    if (
      moduleState.accountId !== Number(accountId) ||
      generation !== mutationSequence
    )
      return null;
    return Promise.all([
      dispatch('fetchPipeline', { accountId }),
      dispatch('fetchStages', { accountId }),
    ]);
  },
  async reorderStages({ dispatch, state: moduleState }, { accountId, ids }) {
    const generation = mutationSequence;
    try {
      await PipelineStagesAPI.reorder(ids);
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        generation !== mutationSequence
      )
        return null;
      throw error;
    }
    if (
      moduleState.accountId !== Number(accountId) ||
      generation !== mutationSequence
    )
      return null;
    return Promise.all([
      dispatch('fetchPipeline', { accountId }),
      dispatch('fetchStages', { accountId }),
    ]);
  },
  async fetchLostReasons(
    { state: moduleState, commit },
    { accountId, params = {} }
  ) {
    const expectedAccountId = Number(accountId);
    cancelRequest('reasons');
    const controller = new AbortController();
    requests.reasons = controller;
    const requestId = nextRequest('reasons');
    try {
      const { data } = await OpportunityLostReasonsAPI.list(params, {
        signal: controller.signal,
      });
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.reasons
      ) {
        commit(SET_LOST_REASONS, camel(data));
      }
      return data;
    } catch (error) {
      if (
        error?.code === 'ERR_CANCELED' ||
        moduleState.accountId !== expectedAccountId
      ) {
        return null;
      }
      throw error;
    } finally {
      if (requests.reasons === controller) requests.reasons = null;
    }
  },
  async createLostReason(
    { dispatch, state: moduleState },
    { accountId, payload }
  ) {
    const generation = mutationSequence;
    try {
      await OpportunityLostReasonsAPI.create(payload);
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        generation !== mutationSequence
      )
        return null;
      throw error;
    }
    if (
      moduleState.accountId !== Number(accountId) ||
      generation !== mutationSequence
    )
      return null;
    return dispatch('fetchLostReasons', { accountId });
  },
  async updateLostReason(
    { dispatch, state: moduleState },
    { accountId, id, payload }
  ) {
    const generation = mutationSequence;
    try {
      await OpportunityLostReasonsAPI.update(id, payload);
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        generation !== mutationSequence
      )
        return null;
      throw error;
    }
    if (
      moduleState.accountId !== Number(accountId) ||
      generation !== mutationSequence
    )
      return null;
    return dispatch('fetchLostReasons', { accountId });
  },
  async deleteLostReason({ dispatch, state: moduleState }, { accountId, id }) {
    const generation = mutationSequence;
    try {
      await OpportunityLostReasonsAPI.delete(id);
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        generation !== mutationSequence
      )
        return null;
      throw error;
    }
    if (
      moduleState.accountId !== Number(accountId) ||
      generation !== mutationSequence
    )
      return null;
    return dispatch('fetchLostReasons', { accountId });
  },
  async fetchList(
    { state: moduleState, commit },
    { accountId, params = {}, append = false, pages = 1 }
  ) {
    const expectedAccountId = Number(accountId);
    cancelRequest('board');
    nextRequest('board');
    commit(SET_UI_FLAGS, { isFetchingBoard: false });
    const requestId = nextRequest('list');
    cancelRequest('list');
    const controller = new AbortController();
    requests.list = controller;
    if (!append) commit(SET_LIST_QUERY, params);
    commit(SET_UI_FLAGS, { isFetchingList: true, error: null });
    try {
      const { data } = await OpportunitiesAPI.getTasks(params, {
        signal: controller.signal,
      });
      if (
        moduleState.accountId !== expectedAccountId ||
        requestId !== requestSequences.list
      )
        return null;
      const result = camel(data);
      for (
        let page = 2;
        page <= pages && result.payload.length < result.meta.count;
        page += 1
      ) {
        // eslint-disable-next-line no-await-in-loop
        const { data: next } = await OpportunitiesAPI.getTasks(
          { ...params, page },
          { signal: controller.signal }
        );
        if (
          moduleState.accountId !== expectedAccountId ||
          requestId !== requestSequences.list
        )
          return null;
        const { payload, meta } = camel(next);
        const ids = new Set(result.payload.map(row => row.id));
        result.payload.push(...payload.filter(row => !ids.has(row.id)));
        result.meta = meta;
      }
      commit(SET_LIST, { ...result, append });
      return data;
    } catch (error) {
      if (error?.code === 'ERR_CANCELED' || error?.name === 'AbortError') {
        return null;
      }
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.list
      ) {
        if (isGone(error)) commit(CLEAR_SALES);
        commit(SET_UI_FLAGS, { error });
      }
      throw error;
    } finally {
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.list
      ) {
        commit(SET_UI_FLAGS, { isFetchingList: false });
      }
      if (requests.list === controller) requests.list = null;
    }
  },
  async fetchBoard(
    { state: moduleState, commit },
    { accountId, params = {}, preservePages = false }
  ) {
    cancelRequest('list');
    nextRequest('list');
    commit(SET_UI_FLAGS, { isFetchingList: false });
    const previousColumns = moduleState.board;
    const closedSince = Date.now() / 1000 - CLOSED_BOARD_WINDOW_SECONDS;
    columnRequests.forEach(request => request.abort());
    columnRequests.clear();
    const expectedAccountId = Number(accountId);
    const requestId = nextRequest('board');
    commit(SET_BOARD_QUERY, params);
    cancelRequest('board');
    const controller = new AbortController();
    requests.board = controller;
    commit(SET_UI_FLAGS, { isFetchingBoard: true, error: null });
    try {
      const { data } = await OpportunitiesAPI.board(params, {
        signal: controller.signal,
      });
      if (
        moduleState.accountId !== expectedAccountId ||
        requestId !== requestSequences.board
      )
        return null;
      const result = camel(data);
      const columns = await Promise.all(
        result.stages.map(async stage => {
          const column = {
            ...stage,
            nextPage: stage.kind === 'open' ? 2 : 1,
            closedSince,
            loading: false,
            hasMore: stage.count > stage.opportunities.length,
          };
          const previous = previousColumns.find(item => item.id === stage.id);
          if (
            preservePages &&
            previous &&
            previous.opportunities.length > column.opportunities.length
          ) {
            return {
              ...column,
              ...(await readColumnPages(
                column,
                params,
                controller.signal,
                previous.opportunities.length
              )),
            };
          }
          return column;
        })
      );
      if (
        moduleState.accountId !== expectedAccountId ||
        requestId !== requestSequences.board
      )
        return null;
      commit(SET_BOARD, columns);
      return data;
    } catch (error) {
      if (error?.code === 'ERR_CANCELED' || error?.name === 'AbortError') {
        return null;
      }
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.board
      ) {
        if (isGone(error)) commit(CLEAR_SALES);
        commit(SET_UI_FLAGS, { error });
      }
      throw error;
    } finally {
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.board
      ) {
        commit(SET_UI_FLAGS, { isFetchingBoard: false });
      }
      if (requests.board === controller) requests.board = null;
    }
  },
  async loadBoardColumn(
    { state: moduleState, commit },
    { accountId, stageId }
  ) {
    const column = moduleState.board.find(item => item.id === stageId);
    if (!column || column.loading || column.hasMore === false) return null;
    const expectedAccountId = Number(accountId);
    const generation = requestSequences.board;
    const request = useAbortableRequest();
    columnRequests.set(stageId, request);
    commit(SET_UI_FLAGS, { error: null });
    commit(PATCH_BOARD_COLUMN, { id: stageId, attributes: { loading: true } });
    try {
      const result = await request.run(signal =>
        readColumnPages(
          column,
          moduleState.boardQuery,
          signal,
          column.opportunities.length + BOARD_PAGE_SIZE
        )
      );
      if (
        !result ||
        moduleState.accountId !== expectedAccountId ||
        generation !== requestSequences.board
      )
        return null;
      commit(PATCH_BOARD_COLUMN, { id: stageId, attributes: result });
      return result;
    } catch (error) {
      if (
        moduleState.accountId !== expectedAccountId ||
        generation !== requestSequences.board
      )
        return null;
      if (isGone(error)) commit(CLEAR_SALES);
      commit(SET_UI_FLAGS, { error });
      throw error;
    } finally {
      if (
        moduleState.accountId === expectedAccountId &&
        generation === requestSequences.board
      ) {
        commit(PATCH_BOARD_COLUMN, {
          id: stageId,
          attributes: { loading: false },
        });
      }
      if (columnRequests.get(stageId) === request)
        columnRequests.delete(stageId);
    }
  },
  async fetchRecord({ state: moduleState, commit }, { accountId, id }) {
    const expectedAccountId = Number(accountId);
    cancelRequest('record');
    const controller = new AbortController();
    requests.record = controller;
    const requestId = nextRequest('record');
    if (moduleState.selected?.id !== Number(id)) commit(SET_SELECTED, null);
    commit(SET_UI_FLAGS, { isFetchingRecord: true, error: null });
    try {
      const { data } = await OpportunitiesAPI.show(id, {
        signal: controller.signal,
      });
      if (
        moduleState.accountId !== expectedAccountId ||
        requestId !== requestSequences.record
      )
        return null;
      const record = camel(opportunityData({ data }));
      commit(SET_RECORD, record);
      commit(SET_SELECTED, record);
      return record;
    } catch (error) {
      if (
        error?.code === 'ERR_CANCELED' ||
        moduleState.accountId !== expectedAccountId
      ) {
        return null;
      }
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.record
      ) {
        if (isGone(error)) commit(DELETE_RECORD, id);
        else commit(SET_UI_FLAGS, { error });
      }
      throw error;
    } finally {
      if (
        moduleState.accountId === expectedAccountId &&
        requestId === requestSequences.record
      ) {
        commit(SET_UI_FLAGS, { isFetchingRecord: false });
      }
      if (requests.record === controller) requests.record = null;
    }
  },
  async create(
    { commit, dispatch, state: moduleState },
    { accountId, payload }
  ) {
    if (moduleState.uiFlags.isMutating) return null;
    const requestGeneration = mutationSequence;
    commit(SET_UI_FLAGS, { isMutating: true });
    try {
      const { data } = await OpportunitiesAPI.create(payload);
      if (
        moduleState.accountId !== Number(accountId) ||
        requestGeneration !== mutationSequence
      )
        return null;
      const record = camel(opportunityData({ data }));
      commit(SET_RECORD, record);
      dispatch('refreshCurrentView');
      if (
        record.contact?.id ===
        Number(moduleState.conversationRecord?.contact?.id)
      ) {
        dispatch('fetchContactOpportunity', {
          accountId,
          contactId: record.contact.id,
        });
      }
      return record;
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        requestGeneration !== mutationSequence
      )
        return null;
      throw error;
    } finally {
      if (
        moduleState.accountId === Number(accountId) &&
        requestGeneration === mutationSequence
      ) {
        commit(SET_UI_FLAGS, { isMutating: false });
      }
    }
  },
  async update(
    { commit, dispatch, state: moduleState },
    { accountId, id, payload, optimistic = false }
  ) {
    if (moduleState.uiFlags.isMutating) return null;
    const requestGeneration = mutationSequence;
    const previous = moduleState.byId[Number(id)];
    const patch = optimistic ? camel(optimistic) : {};
    const rollback = Object.fromEntries(
      Object.keys(patch).map(key => [key, previous[key]])
    );
    if (optimistic) commit('PATCH_OPPORTUNITY', { id: Number(id), ...patch });
    commit(SET_UI_FLAGS, { isMutating: true });
    try {
      const { data } = await OpportunitiesAPI.update(id, payload);
      if (
        moduleState.accountId !== Number(accountId) ||
        requestGeneration !== mutationSequence
      )
        return null;
      const record = camel(opportunityData({ data }));
      commit(SET_RECORD, record);
      if (
        record.contact?.id ===
        Number(moduleState.conversationRecord?.contact?.id)
      ) {
        commit(SET_CONVERSATION_RECORD, record);
      }
      if (optimistic) await dispatch('refreshCurrentView').catch(() => {});
      else dispatch('refreshCurrentView');
      return record;
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        requestGeneration !== mutationSequence
      )
        return null;
      if (isGone(error)) commit(DELETE_RECORD, id);
      else if (optimistic)
        commit('PATCH_OPPORTUNITY', { id: Number(id), ...rollback });
      throw error;
    } finally {
      if (
        moduleState.accountId === Number(accountId) &&
        requestGeneration === mutationSequence
      ) {
        commit(SET_UI_FLAGS, { isMutating: false });
      }
    }
  },
  async transition(
    { commit, dispatch, state: moduleState },
    {
      accountId,
      id,
      action,
      payload,
      optimistic = false,
      waitForRefresh = false,
    }
  ) {
    if (moduleState.uiFlags.isMutating) return null;
    const requestGeneration = mutationSequence;
    const previous = moduleState.byId[Number(id)];
    const rollback = previous && {
      stage: previous.stage,
      status: previous.status,
      stageEnteredAt: previous.stageEnteredAt,
      movementAt: previous.movementAt,
    };
    const optimisticRecord = moduleState.board
      .flatMap(column => column.opportunities)
      .find(row => row.id === Number(id));
    if (optimistic) {
      const stage = moduleState.stages.find(
        item => item.id === payload.pipeline_stage_id
      );
      commit('PATCH_OPPORTUNITY', {
        ...movedOpportunity(
          { id: Number(id), movementAt: previous.movementAt },
          stage
        ),
        status: 'open',
      });
    }
    const targetStage =
      action === 'move' &&
      moduleState.board.find(column => column.id === payload.pipeline_stage_id);
    const optimisticMove =
      optimisticRecord &&
      targetStage &&
      optimisticRecord.stage.id !== targetStage.id;
    if (optimisticMove)
      commit(MOVE_BOARD_RECORD, { record: optimisticRecord, targetStage });
    commit(SET_UI_FLAGS, { isMutating: true });
    try {
      const { data } = await OpportunitiesAPI[action](id, payload);
      if (
        moduleState.accountId !== Number(accountId) ||
        requestGeneration !== mutationSequence
      )
        return null;
      const record = camel(opportunityData({ data }));
      commit(SET_RECORD, record);
      if (
        record.contact?.id ===
        Number(moduleState.conversationRecord?.contact?.id)
      ) {
        dispatch('fetchContactOpportunity', {
          accountId,
          contactId: record.contact.id,
        });
      }
      if (optimistic || waitForRefresh)
        await dispatch('refreshCurrentView').catch(() => {});
      else dispatch('refreshCurrentView');
      return record;
    } catch (error) {
      if (
        optimisticMove &&
        moduleState.accountId === Number(accountId) &&
        requestGeneration === mutationSequence
      ) {
        const current = moduleState.byId[Number(id)];
        commit(MOVE_BOARD_RECORD, {
          record: { ...current, stage: targetStage },
          targetStage: optimisticRecord.stage,
        });
        commit('PATCH_OPPORTUNITY', {
          id: Number(id),
          stage: optimisticRecord.stage,
          stageEnteredAt: optimisticRecord.stageEnteredAt,
          movementAt: optimisticRecord.movementAt,
        });
        // The board may have changed while the move was pending.
        dispatch('refreshCurrentView').catch(() => {});
      }
      if (
        moduleState.accountId !== Number(accountId) ||
        requestGeneration !== mutationSequence
      )
        return null;
      if (isGone(error)) commit(DELETE_RECORD, id);
      else if (optimistic)
        commit('PATCH_OPPORTUNITY', { id: Number(id), ...rollback });
      throw error;
    } finally {
      if (
        moduleState.accountId === Number(accountId) &&
        requestGeneration === mutationSequence
      ) {
        commit(SET_UI_FLAGS, { isMutating: false });
      }
    }
  },
  async remove({ commit, dispatch, state: moduleState }, { accountId, id }) {
    if (moduleState.uiFlags.isMutating) return null;
    const requestGeneration = mutationSequence;
    const currentContactId =
      moduleState.conversationRecord?.id === Number(id)
        ? moduleState.conversationRecord.contact?.id
        : null;
    commit(SET_UI_FLAGS, { isMutating: true });
    try {
      await OpportunitiesAPI.delete(id);
      if (
        moduleState.accountId === Number(accountId) &&
        requestGeneration === mutationSequence
      ) {
        commit(DELETE_RECORD, id);
        const refreshes = [dispatch('refreshCurrentView')];
        if (currentContactId)
          refreshes.push(
            dispatch('fetchContactOpportunity', {
              accountId,
              contactId: currentContactId,
            })
          );
        await Promise.all(refreshes);
        return true;
      }
      return null;
    } catch (error) {
      if (
        moduleState.accountId !== Number(accountId) ||
        requestGeneration !== mutationSequence
      )
        return null;
      throw error;
    } finally {
      if (
        moduleState.accountId === Number(accountId) &&
        requestGeneration === mutationSequence
      ) {
        commit(SET_UI_FLAGS, { isMutating: false });
      }
    }
  },
  handleCreated({ commit, dispatch, state: moduleState }, payload) {
    if (
      !payload?.opportunity ||
      !moduleState.accountId ||
      Number(payload.account_id) !== moduleState.accountId
    )
      return Promise.resolve();
    const record = camel(payload.opportunity);
    commit(SET_RECORD, record);
    const refreshes = [dispatch('refreshFromCable')];
    if (Number(record.contact?.id) === Number(moduleState.currentContactId)) {
      refreshes.push(
        dispatch('fetchContactOpportunity', {
          accountId: moduleState.accountId,
          contactId: moduleState.currentContactId,
        })
      );
    }
    return Promise.all(refreshes);
  },
  handleUpdated({ commit, dispatch, state: moduleState }, payload) {
    if (
      !payload?.opportunity ||
      !moduleState.accountId ||
      Number(payload.account_id) !== moduleState.accountId
    )
      return Promise.resolve();
    const record = camel(payload.opportunity);
    const isSelectedRecord = moduleState.selected?.id === Number(record.id);
    commit(
      SET_RECORD,
      isSelectedRecord && !record.stageChanges
        ? { ...record, stageChanges: [] }
        : record
    );
    const refreshes = [];
    if (isSelectedRecord) {
      refreshes.push(
        dispatch('fetchRecord', {
          accountId: moduleState.accountId,
          id: record.id,
        })
      );
    }
    if (Number(record.contact?.id) === Number(moduleState.currentContactId)) {
      refreshes.push(
        dispatch('fetchContactOpportunity', {
          accountId: moduleState.accountId,
          contactId: moduleState.currentContactId,
        })
      );
    }
    refreshes.push(dispatch('refreshFromCable'));
    return Promise.all(refreshes);
  },
  // The sales of a conversation moved, or someone's access changed. It may name the conversation, never the sale.
  handleInvalidated({ dispatch, state: moduleState }, payload) {
    if (
      !moduleState.accountId ||
      Number(payload?.account_id) !== moduleState.accountId
    )
      return Promise.resolve();
    const { conversation_id: conversationId, access_changed: accessChanged } =
      payload;
    const affects = record =>
      record && (!conversationId || record.conversationId === conversationId);
    const { selected, conversationRecord, currentContactId } = moduleState;
    const refreshes = [dispatch('refreshFromCable')];
    if (affects(selected)) refreshes.push(dispatch('revalidateSelected'));
    if (accessChanged && currentContactId && affects(conversationRecord))
      refreshes.push(
        dispatch('fetchContactOpportunity', {
          accountId: moduleState.accountId,
          contactId: currentContactId,
        })
      );
    return Promise.all(refreshes).catch(() => {});
  },
  // Membership of inboxes and teams travels in the account cache event.
  revalidate({ dispatch, state: moduleState }) {
    return dispatch('handleInvalidated', {
      account_id: moduleState.accountId,
      access_changed: true,
    });
  },
  revalidateSelected({ dispatch, state: moduleState }) {
    if (!moduleState.selected) return Promise.resolve();
    return dispatch('fetchRecord', {
      accountId: moduleState.accountId,
      id: moduleState.selected.id,
    }).catch(() => {});
  },
  closeRecord({ commit }) {
    cancelRequest('record');
    commit(SET_SELECTED, null);
  },
  async refreshFromCable({ dispatch }) {
    const current = cableRefresh;
    if (current.running) {
      current.again = true;
      return;
    }
    current.running = true;
    try {
      await dispatch('refreshCurrentView');
    } finally {
      if (current === cableRefresh)
        current.timer = setTimeout(() => {
          current.running = false;
          if (!current.again) return;
          current.again = false;
          dispatch('refreshFromCable').catch(() => {});
        }, CABLE_REFRESH_GAP);
    }
  },
  refreshCurrentView({ state: moduleState, dispatch, rootState }) {
    const route = rootState.route;
    if (!route?.name?.startsWith('sales_dashboard_')) return Promise.resolve();
    const accountId = moduleState.accountId;
    if (route.name === 'sales_dashboard_board') {
      return dispatch('fetchBoard', {
        accountId,
        params: moduleState.boardQuery || {},
        preservePages: true,
      });
    }
    return dispatch('fetchList', {
      accountId,
      params: moduleState.listQuery || {},
      pages: moduleState.meta.currentPage,
    });
  },
  cancelRequests() {
    resetCableRefresh();
    columnRequests.forEach(request => request.abort());
    columnRequests.clear();
    Object.keys(requestSequences).forEach(key => {
      requestSequences[key] += 1;
    });
    Object.keys(requests).forEach(cancelRequest);
  },
};

export default {
  namespaced: true,
  state,
  getters,
  mutations,
  actions,
};
