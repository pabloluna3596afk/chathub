import axios from 'axios';
import { actions } from '../../contacts/actions';
import types from '../../../mutation-types';

vi.mock('axios');
global.axios = axios;
beforeEach(() => vi.resetAllMocks());

const response = id => ({ data: { payload: [{ id }], meta: { count: id } } });
const cases = [
  ['get', { page: 1 }],
  ['active', { page: 1 }],
  ['search', { search: 'Ana', page: 1 }],
  ['search', { search: 'Ana', page: 2, append: true }],
  ['filter', { queryPayload: { payload: [] } }],
];

it.each(cases)(
  'ignores a late %s response after a newer list',
  async (action, params) => {
    const commit = vi.fn();
    let resolveOld;
    const pending = new Promise(resolve => {
      resolveOld = resolve;
    });
    axios.get.mockReturnValueOnce(pending);
    axios.post.mockReturnValueOnce(pending);
    const old = actions[action]({ commit }, params);
    axios.get.mockReset().mockResolvedValue(response(2));
    await actions.get({ commit }, { page: 2 });
    commit.mockClear();
    resolveOld(response(1));
    await old;
    expect(commit).not.toHaveBeenCalled();
  }
);

it.each(cases)(
  'ignores a late %s error while the newer list is loading',
  async (action, params) => {
    const commit = vi.fn();
    let rejectOld;
    const pending = new Promise((_, reject) => {
      rejectOld = reject;
    });
    axios.get.mockReturnValueOnce(pending);
    axios.post.mockReturnValueOnce(pending);
    const old = actions[action]({ commit }, params);
    let resolveNew;
    axios.get.mockReset().mockImplementation(
      () =>
        new Promise(resolve => {
          resolveNew = resolve;
        })
    );
    const current = actions.get({ commit }, { page: 2 });
    commit.mockClear();
    rejectOld(new Error('old failure'));
    await old;
    expect(commit).not.toHaveBeenCalled();
    resolveNew(response(2));
    await current;
    expect(commit).toHaveBeenCalledWith(types.SET_CONTACTS, [{ id: 2 }]);
  }
);

it('does not let a message bubble lookup supersede the list or change its spinner', async () => {
  const commit = vi.fn();
  let resolveList;
  axios.get.mockImplementation(
    () =>
      new Promise(resolve => {
        resolveList = resolve;
      })
  );
  const list = actions.get({ commit });
  commit.mockClear();
  axios.post.mockReset().mockResolvedValue(response(9));
  const result = await actions.filter(
    { commit },
    { resetState: false, queryPayload: { payload: [] } }
  );
  expect(result).toEqual([{ id: 9 }]);
  expect(commit).not.toHaveBeenCalled();
  resolveList(response(2));
  await list;
  expect(commit).toHaveBeenCalledWith(types.SET_CONTACTS, [{ id: 2 }]);
});
