import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import { createI18n } from 'vue-i18n';
import es from 'dashboard/i18n/locale/es/conversation.json';
import en from 'dashboard/i18n/locale/en/conversation.json';
import ResolveAction from '../ResolveAction.vue';

const change = vi.fn();
vi.mock('dashboard/composables/useConversationStatusActions', () => ({
  useConversationStatusActions: () => ({
    currentChat: ref({ status: 'open' }),
    isLoading: ref(false),
    resolveAttributesModalRef: ref(null),
    attemptStatusChange: change,
    handleResolveWithAttributes: vi.fn(),
  }),
}));
vi.mock('dashboard/composables/useKeyboardEvents', () => ({
  useKeyboardEvents: vi.fn(),
}));
vi.mock('dashboard/composables/emitter', () => ({ useEmitter: vi.fn() }));

describe.each([
  ['es', es, 'Resolver', 'Marcar como resuelta'],
  ['en', en, 'Resolve', 'Mark as resolved'],
])('standard %s resolution wording', (locale, messages, action, markAs) => {
  it('uses the ordinary locale text and sends the original status', async () => {
    const i18n = createI18n({
      legacy: false,
      locale,
      messages: { [locale]: messages },
    });
    const wrapper = shallowMount(ResolveAction, {
      global: { plugins: [i18n] },
    });
    const button = wrapper.findComponent({ name: 'Button' });

    expect(button.props('label')).toBe(action);
    expect(i18n.global.t('CONVERSATION.CARD_CONTEXT_MENU.RESOLVED')).toBe(
      markAs
    );
    await button.trigger('click');
    expect(change).toHaveBeenLastCalledWith('resolved');
    wrapper.unmount();
  });
});
