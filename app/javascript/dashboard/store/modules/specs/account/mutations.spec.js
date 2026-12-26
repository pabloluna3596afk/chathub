import * as types from '../../../mutation-types';
import { mutations } from '../../accounts';

const accountData = {
  id: 1,
  name: 'Company one',
  locale: 'en',
};

describe('#mutations', () => {
  describe('#ADD_ACCOUNT', () => {
    it('push contact data to the store', () => {
      const state = {
        records: [],
      };
      mutations[types.default.ADD_ACCOUNT](state, accountData);
      expect(state.records).toEqual([accountData]);
    });
  });

  describe('#EDIT_ACCOUNT', () => {
    it('update contact', () => {
      const state = {
        records: [{ ...accountData, locale: 'fr' }],
      };
      mutations[types.default.EDIT_ACCOUNT](state, accountData);
      expect(state.records).toEqual([accountData]);
    });
  });

  describe('limits come from their own request', () => {
    const limits = {
      captain: { internal: { total_count: 500, consumed: 412 } },
    };

    it('keeps the limits when the account answers after them', () => {
      const state = { records: [{ id: 1, name: 'A' }] };
      mutations[types.default.SET_ACCOUNT_LIMITS](state, { id: 1, limits });
      mutations[types.default.ADD_ACCOUNT](state, { id: 1, name: 'B' });
      expect(state.records[0]).toEqual({ id: 1, name: 'B', limits });
    });

    it('keeps the limits when the account answers before them', () => {
      const state = { records: [] };
      mutations[types.default.SET_ACCOUNT_LIMITS](state, { id: 2, limits });
      expect(state.records).toEqual([]);
      mutations[types.default.ADD_ACCOUNT](state, { id: 2, name: 'B' });
      expect(state.records[0]).toEqual({ id: 2, name: 'B', limits });
    });

    it('keeps them after an edit and lets newer limits win', () => {
      const state = { records: [{ id: 3, name: 'A' }] };
      mutations[types.default.SET_ACCOUNT_LIMITS](state, { id: 3, limits });
      mutations[types.default.EDIT_ACCOUNT](state, { id: 3, name: 'C' });
      expect(state.records[0].limits).toEqual(limits);
      const newer = {
        captain: { internal: { total_count: 500, consumed: 450 } },
      };
      mutations[types.default.ADD_ACCOUNT](state, {
        id: 3,
        name: 'C',
        limits: newer,
      });
      expect(state.records[0].limits).toEqual(newer);
    });
  });
});
