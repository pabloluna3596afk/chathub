import axios from 'axios';
import { actions } from '../../campaigns';
import * as types from '../../../mutation-types';
import campaignList from './fixtures';

const commit = vi.fn();
global.axios = axios;
vi.mock('axios');

describe('#actions', () => {
  describe('#get', () => {
    it('sends correct actions if API is success', async () => {
      axios.get.mockResolvedValue({
        data: campaignList,
        headers: { 'x-whatsapp-total-count': '8' },
      });
      await actions.get({ commit, state: { sort: '-scheduled_at' } });
      expect(commit.mock.calls).toEqual([
        [types.default.SET_CAMPAIGN_UI_FLAG, { isFetching: true }],
        ['setWhatsAppTotal', 8],
        ['setSort', '-scheduled_at'],
        [types.default.SET_CAMPAIGNS, campaignList],
        [types.default.SET_CAMPAIGN_UI_FLAG, { isFetching: false }],
      ]);
    });
    it('sends correct actions if API is error', async () => {
      axios.get.mockRejectedValue({ message: 'Incorrect header' });
      await actions.get({ commit, state: { sort: '-scheduled_at' } });
      expect(commit.mock.calls).toEqual([
        [types.default.SET_CAMPAIGN_UI_FLAG, { isFetching: true }],
        [types.default.SET_CAMPAIGN_UI_FLAG, { isFetching: false }],
      ]);
    });
  });
  it('requests the selected sort and retains it only after success', async () => {
    axios.get.mockResolvedValue({
      data: campaignList,
      headers: { 'x-whatsapp-total-count': '8' },
    });
    await actions.get({ commit, state: { sort: '-scheduled_at' } }, 'title');
    expect(axios.get).toHaveBeenCalledWith(expect.any(String), {
      params: { sort: 'title' },
      signal: expect.any(AbortSignal),
    });
    expect(commit).toHaveBeenCalledWith('setSort', 'title');
  });

  it('aborts superseded order requests and ignores their late response', async () => {
    let resolveFirst;
    axios.get.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveFirst = resolve;
        })
    );
    const first = actions.get(
      { commit, state: { sort: '-scheduled_at' } },
      'title'
    );
    const signal = axios.get.mock.calls.at(-1)[1].signal;
    axios.get.mockResolvedValueOnce({
      data: campaignList,
      headers: { 'x-whatsapp-total-count': '8' },
    });
    await actions.get(
      { commit, state: { sort: '-scheduled_at' } },
      '-audience'
    );
    expect(signal.aborted).toBe(true);
    resolveFirst({ data: [] });
    await first;
    expect(commit).not.toHaveBeenCalledWith('setSort', 'title');
    expect(commit).toHaveBeenCalledWith('setSort', '-audience');
  });

  describe('#create', () => {
    it('sends correct actions if API is success', async () => {
      axios.post.mockResolvedValue({ data: campaignList[0] });
      await actions.create({ commit }, campaignList[0]);
      expect(commit.mock.calls).toEqual([
        [types.default.SET_CAMPAIGN_UI_FLAG, { isCreating: true }],
        [types.default.ADD_CAMPAIGN, campaignList[0]],
        [types.default.SET_CAMPAIGN_UI_FLAG, { isCreating: false }],
      ]);
    });
    it('sends correct actions if API is error', async () => {
      axios.post.mockRejectedValue({ message: 'Incorrect header' });
      await expect(actions.create({ commit })).rejects.toThrow(Error);
      expect(commit.mock.calls).toEqual([
        [types.default.SET_CAMPAIGN_UI_FLAG, { isCreating: true }],
        [types.default.SET_CAMPAIGN_UI_FLAG, { isCreating: false }],
      ]);
    });
  });

  describe('#update', () => {
    it('sends correct actions if API is success', async () => {
      axios.patch.mockResolvedValue({ data: campaignList[0] });
      await actions.update({ commit }, campaignList[0]);
      expect(commit.mock.calls).toEqual([
        [types.default.SET_CAMPAIGN_UI_FLAG, { isUpdating: true }],
        [types.default.EDIT_CAMPAIGN, campaignList[0]],
        [types.default.SET_CAMPAIGN_UI_FLAG, { isUpdating: false }],
      ]);
    });
    it('sends correct actions if API is error', async () => {
      axios.patch.mockRejectedValue({ message: 'Incorrect header' });
      await expect(actions.update({ commit }, campaignList[0])).rejects.toThrow(
        Error
      );
      expect(commit.mock.calls).toEqual([
        [types.default.SET_CAMPAIGN_UI_FLAG, { isUpdating: true }],
        [types.default.SET_CAMPAIGN_UI_FLAG, { isUpdating: false }],
      ]);
    });
  });

  describe('#delete', () => {
    it('sends correct actions if API is success', async () => {
      axios.delete.mockResolvedValue({ data: campaignList[0] });
      await actions.delete({ commit }, campaignList[0].id);
      expect(commit.mock.calls).toEqual([
        [types.default.SET_CAMPAIGN_UI_FLAG, { isDeleting: true }],
        [types.default.DELETE_CAMPAIGN, campaignList[0].id],
        [types.default.SET_CAMPAIGN_UI_FLAG, { isDeleting: false }],
      ]);
    });
    it('sends correct actions if API is error', async () => {
      axios.delete.mockRejectedValue({ message: 'Incorrect header' });
      await expect(
        actions.delete({ commit }, campaignList[0].id)
      ).rejects.toThrow(Error);
      expect(commit.mock.calls).toEqual([
        [types.default.SET_CAMPAIGN_UI_FLAG, { isDeleting: true }],
        [types.default.SET_CAMPAIGN_UI_FLAG, { isDeleting: false }],
      ]);
    });
  });
});
