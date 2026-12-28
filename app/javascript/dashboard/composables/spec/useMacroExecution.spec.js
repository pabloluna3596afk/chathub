import { flushPromises } from '@vue/test-utils';
import { useAlert } from 'dashboard/composables';
import { useStore } from 'dashboard/composables/store';
import {
  resolutionRequest,
  finishResolutionRequest,
} from '../useResolutionRequest';
import { useMacroExecution } from '../useMacroExecution';

vi.mock('dashboard/composables/store');
vi.mock('dashboard/composables');
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
const dispatch = vi.fn();

describe('macro resolution entry point', () => {
  beforeEach(() => {
    finishResolutionRequest(false);
    dispatch.mockReset().mockResolvedValue(undefined);
    useStore.mockReturnValue({ dispatch, getters: { getCurrentAccountId: 1 } });
  });
  afterEach(() => finishResolutionRequest(false));

  it.each([
    { action_name: 'resolve_conversation', action_params: [] },
    { action_name: 'change_status', action_params: ['resolved'] },
    { action_name: 'change_status', action_params: [1] },
  ])('defers %j to the header form', async action => {
    useMacroExecution().execute({ id: 7, actions: [action] }, 42);
    expect(resolutionRequest.value.conversationId).toBe(42);
    expect(dispatch).not.toHaveBeenCalled();
    await resolutionRequest.value.action();
    expect(dispatch).toHaveBeenCalledWith('macros/execute', {
      macroId: 7,
      conversationIds: [42],
    });
  });

  it('does not execute a cancelled resolving macro', async () => {
    useMacroExecution().execute(
      { id: 7, actions: [{ action_name: 'resolve_conversation' }] },
      42
    );
    finishResolutionRequest(false);
    await flushPromises();
    expect(dispatch).not.toHaveBeenCalled();
  });

  it('propagates deferred errors so the form keeps the draft', async () => {
    useMacroExecution().execute(
      { id: 7, actions: [{ action_name: 'resolve_conversation' }] },
      42
    );
    dispatch.mockRejectedValueOnce(new Error('rejected'));
    await expect(resolutionRequest.value.action()).rejects.toThrow('rejected');
  });

  it.each(['add_label', 'change_status'])(
    'executes nonresolving %s immediately',
    async actionName => {
      useMacroExecution().execute(
        {
          id: 7,
          actions: [{ action_name: actionName, action_params: ['open'] }],
        },
        42
      );
      await flushPromises();
      expect(resolutionRequest.value).toBeNull();
      expect(dispatch).toHaveBeenCalledWith(
        'macros/execute',
        expect.anything()
      );
    }
  );

  it('reports immediate execution errors', async () => {
    dispatch.mockRejectedValueOnce(new Error('failed'));
    const { execute, executingMacroId } = useMacroExecution();
    execute({ id: 7, actions: [{ action_name: 'add_label' }] }, 42);
    await flushPromises();
    expect(useAlert).toHaveBeenCalledWith('MACROS.ERROR');
    expect(executingMacroId.value).toBeNull();
  });
});
