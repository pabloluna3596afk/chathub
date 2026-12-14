import { createStore } from 'vuex';
import bulkActions from '../../bulkActions';
import BulkActionsAPI from 'dashboard/api/bulkActions';

vi.mock('dashboard/api/bulkActions', () => ({ default: { create: vi.fn() } }));

describe('reported bulk results', () => {
  it('keeps failures selected and ignores a second submission in flight', async () => {
    const store = createStore({
      modules: {
        bulkActions: {
          ...bulkActions,
          state: {
            selectedConversationIds: [1, 2],
            results: [],
            uiFlags: { isUpdating: false },
          },
        },
      },
    });
    let resolve;
    BulkActionsAPI.create.mockImplementation(
      () =>
        new Promise(done => {
          resolve = done;
        })
    );
    const payload = {
      type: 'Conversation',
      ids: [1, 2],
      fields: { status: 'resolved' },
    };
    const first = store.dispatch('bulkActions/process', payload);
    await store.dispatch('bulkActions/process', payload);
    expect(BulkActionsAPI.create).toHaveBeenCalledOnce();
    resolve({
      data: {
        results: [
          { id: 1, status: 'updated' },
          { id: 2, status: 'unavailable' },
        ],
      },
    });
    await first;
    expect(store.getters['bulkActions/getSelectedConversationIds']).toEqual([
      2,
    ]);
    expect(store.getters['bulkActions/getResults']).toHaveLength(2);
    expect(store.getters['bulkActions/getUIFlags'].isUpdating).toBe(false);
  });

  it('splits a long selection into bounded requests and aggregates exact IDs', async () => {
    const ids = Array.from({ length: 201 }, (_, i) => i + 1);
    const store = createStore({
      modules: {
        bulkActions: {
          ...bulkActions,
          state: {
            selectedConversationIds: ids,
            results: [],
            uiFlags: { isUpdating: false },
          },
        },
      },
    });
    BulkActionsAPI.create.mockImplementation(async payload => ({
      data: { results: payload.ids.map(id => ({ id, status: 'updated' })) },
    }));
    await store.dispatch('bulkActions/process', {
      type: 'Conversation',
      ids,
      fields: { status: 'open' },
    });
    expect(
      BulkActionsAPI.create.mock.calls.map(([payload]) => payload.ids.length)
    ).toEqual([200, 1]);
    expect(store.getters['bulkActions/getResults']).toHaveLength(201);
    expect(store.getters['bulkActions/getSelectedConversationIds']).toEqual([]);
  });
});
