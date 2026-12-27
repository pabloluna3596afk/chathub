import { ref } from 'vue';
import { useStore, useStoreGetters } from 'dashboard/composables/store';
import { useConversationStatusActions } from '../useConversationStatusActions';
import { useAlert } from 'dashboard/composables';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';

vi.mock('dashboard/composables/store');
vi.mock('dashboard/composables');
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ updateUISettings: vi.fn() }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/useBusinessRulesStatusGuard', () => ({
  useBusinessRulesStatusGuard: () => ({ checkStatusChange: vi.fn() }),
}));

describe('status attribute patches', () => {
  it.each([false, true])(
    'sends only edits when openSnoozeAfter=%s',
    async openSnoozeAfter => {
      const dispatch = vi.fn().mockResolvedValue(undefined);
      useStore.mockReturnValue({ dispatch });
      useStoreGetters.mockReturnValue({
        getSelectedChat: ref({
          id: 42,
          custom_attributes: { history: 'stale' },
          meta: { sender: { id: 7, custom_attributes: { history: 'stale' } } },
        }),
      });
      const { handleResolveWithAttributes } = useConversationStatusActions();
      await handleResolveWithAttributes({
        attributes: { priority: 'high' },
        contactAttributes: { day: '2026-12-02' },
        context: { status: 'resolved', openSnoozeAfter },
      });
      expect(dispatch).toHaveBeenNthCalledWith(1, 'contacts/update', {
        id: 7,
        customAttributes: { day: '2026-12-02' },
      });
      expect(dispatch).toHaveBeenNthCalledWith(
        2,
        openSnoozeAfter ? 'updateCustomAttributes' : 'toggleStatus',
        expect.objectContaining({
          conversationId: 42,
          customAttributes: { priority: 'high' },
        })
      );
    }
  );
});

describe('closing feedback', () => {
  it('focuses the requirements panel without repeating its fields in a toast', async () => {
    useStore.mockReturnValue({
      dispatch: vi.fn().mockRejectedValue({
        response: {
          status: 422,
          data: { errors: { status: [{ code: 'required_on_resolve' }] } },
        },
      }),
    });
    useStoreGetters.mockReturnValue({
      getSelectedChat: ref({ id: 42, status: 'open' }),
    });
    const emit = vi.spyOn(emitter, 'emit');

    await useConversationStatusActions().toggleStatus('resolved');

    expect(emit).toHaveBeenCalledWith(
      BUS_EVENTS.FOCUS_CLOSURE_REQUIREMENTS,
      42
    );
    expect(useAlert).not.toHaveBeenCalled();
    emit.mockRestore();
  });

  it('still shows an unrelated validation failure', async () => {
    useStore.mockReturnValue({
      dispatch: vi.fn().mockRejectedValue({
        response: { status: 422, data: { message: 'Contact is invalid' } },
      }),
    });
    useStoreGetters.mockReturnValue({
      getSelectedChat: ref({ id: 42, status: 'open' }),
    });

    await useConversationStatusActions().toggleStatus('resolved');

    expect(useAlert).toHaveBeenCalledWith('Contact is invalid');
  });
});
