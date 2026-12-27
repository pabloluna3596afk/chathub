import { ref } from 'vue';
import { useStore, useStoreGetters } from 'dashboard/composables/store';
import { useConversationStatusActions } from '../useConversationStatusActions';
import {
  requestConversationResolution,
  resolutionRequest,
  finishResolutionRequest,
} from '../useResolutionRequest';
import ConversationAPI from 'dashboard/api/conversations';
import { openCommandBar } from 'dashboard/helper/commandbar/openCommandBar';

const state = vi.hoisted(() => ({ guard: {}, check: vi.fn() }));
vi.mock('dashboard/composables/store');
vi.mock('dashboard/composables');
vi.mock('dashboard/helper/commandbar/openCommandBar', () => ({
  openCommandBar: vi.fn(),
}));
vi.mock('dashboard/api/conversations', () => ({
  default: { getClosureRequirements: vi.fn() },
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/useBusinessRulesStatusGuard', () => ({
  useBusinessRulesStatusGuard: () => ({ checkStatusChange: state.check }),
}));
const dispatch = vi.fn();
let actions;
let modal;

beforeEach(() => {
  finishResolutionRequest(false);
  state.guard = { requiredAttributes: [], missingAttributes: [] };
  state.check.mockImplementation(() => state.guard);
  dispatch.mockReset().mockResolvedValue(undefined);
  useStore.mockReturnValue({ dispatch });
  useStoreGetters.mockReturnValue({
    getSelectedChat: ref({
      id: 42,
      account_id: 1,
      custom_attributes: { history: 'saved' },
      meta: { sender: { id: 7 } },
    }),
  });
  actions = useConversationStatusActions();
  modal = { open: vi.fn(), setError: vi.fn() };
  actions.resolveAttributesModalRef.value = modal;
});
afterEach(() => finishResolutionRequest(false));

describe('shared resolution entry point', () => {
  it('does not prepare a conversation with the same display id in another account', async () => {
    requestConversationResolution(42, 2);
    await actions.prepareResolutionRequest(resolutionRequest.value);
    expect(dispatch).not.toHaveBeenCalled();
    expect(modal.open).not.toHaveBeenCalled();
  });
  it('keeps snoozing in its existing dialog and continues to the date palette', async () => {
    state.guard = {
      requiredAttributes: [{ value: 'day' }],
      missingAttributes: [{ value: 'day' }],
    };
    actions.openSnoozeModal();
    const context = modal.open.mock.calls[0][2];
    expect(context).toMatchObject({ status: 'snoozed', openSnoozeAfter: true });
    await context.submit({ attributes: { day: 'today' }, context });
    expect(dispatch).toHaveBeenCalledWith('updateCustomAttributes', {
      conversationId: 42,
      customAttributes: { day: 'today' },
    });
    expect(openCommandBar).toHaveBeenCalledWith({
      page: 'snooze_conversation',
    });
    expect(resolutionRequest.value).toBeNull();
  });

  it('continues a pending status change after the shared form saves its fields', async () => {
    state.guard = {
      requiredAttributes: [{ value: 'day' }],
      missingAttributes: [{ value: 'day' }],
    };
    await actions.attemptStatusChange('pending');
    const context = modal.open.mock.calls[0][2];
    await context.submit({ attributes: { day: 'today' }, context });
    expect(dispatch).toHaveBeenCalledWith('toggleStatus', {
      conversationId: 42,
      status: 'pending',
      snoozedUntil: null,
      customAttributes: { day: 'today' },
    });
    expect(resolutionRequest.value).toBeNull();
  });
  it('queues a requested resolution for the header', async () => {
    const result = actions.toggleStatus('resolved');
    expect(resolutionRequest.value.conversationId).toBe(42);
    expect(dispatch).not.toHaveBeenCalled();
    finishResolutionRequest(false);
    expect(await result).toBe(false);
  });

  it('resolves directly when no requirements are missing', async () => {
    const result = requestConversationResolution(42, 1);
    await actions.prepareResolutionRequest(resolutionRequest.value);
    expect(await result).toBe(true);
    expect(modal.open).not.toHaveBeenCalled();
    expect(dispatch).toHaveBeenCalledWith('toggleStatus', {
      conversationId: 42,
      status: 'resolved',
      snoozedUntil: null,
    });
  });

  it('opens the form instead of mutating when fields are missing', async () => {
    state.guard = {
      requiredAttributes: [{ value: 'day' }],
      missingAttributes: [{ value: 'day' }],
    };
    requestConversationResolution(42, 1);
    await actions.prepareResolutionRequest(resolutionRequest.value);
    expect(dispatch).toHaveBeenCalledTimes(1);
    expect(modal.open).toHaveBeenCalledWith(
      [{ value: 'day' }],
      { history: 'saved' },
      expect.objectContaining({ status: 'resolved' }),
      {}
    );
  });

  it('passes an unexpected server rejection to the open form', async () => {
    const error = {
      response: {
        status: 422,
        data: { errors: { status: [{ attribute_key: 'unexpected' }] } },
      },
    };
    dispatch.mockImplementation(action =>
      action === 'toggleStatus' ? Promise.reject(error) : Promise.resolve()
    );
    requestConversationResolution(42, 1);
    await actions.prepareResolutionRequest(resolutionRequest.value);
    expect(modal.open).toHaveBeenCalled();
    expect(modal.setError).toHaveBeenCalledWith(error);
  });

  it('saves only edited attributes and preserves unrelated saved fields', async () => {
    await actions.handleResolveWithAttributes({
      attributes: { day: '2026-12-02' },
      contactAttributes: { customer: 'new' },
      context: { status: 'resolved' },
    });
    expect(dispatch).toHaveBeenNthCalledWith(1, 'contacts/update', {
      id: 7,
      customAttributes: { customer: 'new' },
    });
    expect(dispatch).toHaveBeenNthCalledWith(2, 'toggleStatus', {
      conversationId: 42,
      status: 'resolved',
      snoozedUntil: null,
      customAttributes: { day: '2026-12-02' },
    });
  });

  it('preflights a resolving macro after saving edits and preserves its order', async () => {
    const macro = vi.fn();
    ConversationAPI.getClosureRequirements.mockResolvedValue({
      data: { allowed: true },
    });
    state.guard = {
      requiredAttributes: [{ value: 'day' }],
      missingAttributes: [{ value: 'day' }],
    };
    const result = requestConversationResolution(42, 1, macro);
    await actions.prepareResolutionRequest(resolutionRequest.value);
    await modal.open.mock.calls[0][2].submit({ attributes: { day: 'today' } });
    expect(dispatch).toHaveBeenCalledWith('updateCustomAttributes', {
      conversationId: 42,
      customAttributes: { day: 'today' },
    });
    expect(ConversationAPI.getClosureRequirements).toHaveBeenCalledWith(42);
    expect(macro).toHaveBeenCalledOnce();
    expect(await result).toBe(true);
    expect(
      dispatch.mock.calls.some(([action]) => action === 'toggleStatus')
    ).toBe(false);
  });
});
