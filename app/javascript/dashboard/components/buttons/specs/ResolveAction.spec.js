import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import {
  requestConversationResolution,
  resolutionRequest,
  finishResolutionRequest,
} from 'dashboard/composables/useResolutionRequest';
import ResolveAction from '../ResolveAction.vue';
const state = vi.hoisted(() => ({
  chat: null,
  change: vi.fn(),
  prepare: vi.fn(),
}));
vi.mock('dashboard/composables/useConversationStatusActions', () => ({
  useConversationStatusActions: () => ({
    currentChat: ref(state.chat),
    isLoading: ref(false),
    resolveAttributesModalRef: ref(null),
    attemptStatusChange: state.change,
    handleResolveWithAttributes: vi.fn(),
    prepareResolutionRequest: state.prepare,
  }),
}));
vi.mock('dashboard/composables/useKeyboardEvents', () => ({
  useKeyboardEvents: vi.fn(),
}));
vi.mock('dashboard/composables/emitter', () => ({ useEmitter: vi.fn() }));
describe('ResolveAction visible status', () => {
  it.each([
    [
      { status: 'pending', captain_state: 'ai' },
      'CONVERSATION.HEADER.RESOLVE_ACTION',
      'resolved',
    ],
    [
      { status: 'pending', display_status: 'open' },
      'CONVERSATION.HEADER.RESOLVE_ACTION',
      'resolved',
    ],
    [{ status: 'pending' }, 'CONVERSATION.HEADER.OPEN_ACTION', 'open'],
  ])('uses visible state for %j', async (chat, label, status) => {
    state.chat = chat;
    const wrapper = shallowMount(ResolveAction);
    const button = wrapper.findComponent({ name: 'Button' });
    expect(button.props('label')).toBe(label);
    await button.trigger('click');
    expect(state.change).toHaveBeenLastCalledWith(status);
    wrapper.unmount();
  });

  it('preserves a queued request for another account while this header unmounts', () => {
    state.chat = { id: 42, account_id: 1, status: 'open' };
    state.prepare.mockClear();
    requestConversationResolution(42, 2);
    const wrapper = shallowMount(ResolveAction);
    expect(state.prepare).not.toHaveBeenCalled();
    wrapper.unmount();
    expect(resolutionRequest.value.accountId).toBe(2);
    finishResolutionRequest(false);
  });

  it('cancels its own in-flight request on unmount', async () => {
    state.chat = { id: 42, account_id: 1, status: 'open' };
    const result = requestConversationResolution(42, 1);
    const wrapper = shallowMount(ResolveAction);
    expect(state.prepare).toHaveBeenCalledWith(resolutionRequest.value);
    wrapper.unmount();
    expect(await result).toBe(false);
    expect(resolutionRequest.value).toBeNull();
  });
});
