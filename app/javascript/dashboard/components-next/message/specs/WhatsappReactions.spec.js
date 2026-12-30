import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import { createI18n } from 'vue-i18n';
import es from 'dashboard/i18n/locale/es/conversation.json';
import WhatsappReactions from '../WhatsappReactions.vue';
import MessageApi from 'dashboard/api/inbox/message';
import { useAlert } from 'dashboard/composables';

vi.mock('dashboard/api/inbox/message', () => ({ default: { react: vi.fn() } }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
const render = props =>
  mount(WhatsappReactions, {
    props: { messageId: 7, conversationId: 3, ...props },
    global: {
      plugins: [
        createStore({ actions: { updateMessage: vi.fn() } }),
        createI18n({ legacy: false, locale: 'es', messages: { es } }),
      ],
      stubs: {
        EmojiIconPicker: {
          template:
            "<button data-full-emoji @click=\"$emit('select', { value: '👨‍👩‍👧‍👦' })\">family</button>",
        },
      },
    },
  });

describe('WhatsApp reactions', () => {
  it('shows the approved shortcuts and preserves a full family emoji', async () => {
    const wrapper = render({ pickerOnly: true });
    expect(wrapper.findAll('button').length).toBe(7);
    expect(wrapper.text()).toContain('👍');
    MessageApi.react.mockResolvedValue({ data: { reaction_only: true } });
    await wrapper.findAll('button').at(-1).trigger('click');
    await wrapper.get('[data-full-emoji]').trigger('click');
    await flushPromises();
    expect(MessageApi.react).toHaveBeenCalledWith(3, 7, '👨‍👩‍👧‍👦');
    expect(wrapper.emitted('selected')).toHaveLength(1);
  });

  it('keeps the bubble slot without any hover control', () => {
    const wrapper = render();
    expect(wrapper.find('button').exists()).toBe(false);
    expect(wrapper.find('[data-reaction-picker]').exists()).toBe(false);
  });

  it('marks a custom business reaction in the menu and removes it through the same endpoint', async () => {
    const wrapper = render({
      pickerOnly: true,
      reactions: { business: { emoji: '🎉' } },
    });
    const selected = wrapper.get('button[aria-pressed="true"]');
    expect(selected.text()).toBe('🎉');
    expect(selected.attributes('aria-label')).toBe('Quitar 🎉');
    expect(selected.classes()).toContain('!bg-n-blue-3');
    expect(wrapper.findAll('button')).toHaveLength(8);
    await selected.trigger('click');
    await flushPromises();
    expect(MessageApi.react).toHaveBeenCalledWith(3, 7, '🎉');
  });

  it('updates the marked quick reaction when the shared state changes', async () => {
    const wrapper = render({
      pickerOnly: true,
      reactions: { business: { emoji: '👍' } },
    });
    expect(wrapper.get('button[aria-pressed="true"]').text()).toBe('👍');
    await wrapper.setProps({ reactions: { business: { emoji: '❤️' } } });
    expect(wrapper.get('button[aria-pressed="true"]').text()).toBe('❤️');
    await wrapper.setProps({ reactions: {} });
    expect(wrapper.find('button[aria-pressed="true"]').exists()).toBe(false);
  });

  it('shows both participants and hides controls when ineligible', () => {
    const wrapper = render({
      reactions: {
        contact: { emoji: '👍' },
        business: { emoji: '🇪🇨', userName: 'Elena' },
      },
      unavailableReason: 'WINDOW',
    });
    expect(wrapper.get('[data-message-reactions]').text()).toContain('👍');
    expect(wrapper.get('[data-message-reactions]').text()).toContain('🇪🇨');
    expect(wrapper.find('[data-reaction-picker]').exists()).toBe(false);
    expect(wrapper.findAll('[role=img]').at(-1).classes()).toContain(
      'bg-n-blue-3'
    );
  });

  it.each(['WINDOW', 'MESSAGE', 'PERMISSION', 'PROVIDER'])(
    'omits controls and text for %s',
    unavailableReason => {
      const wrapper = render({ pickerOnly: true, unavailableReason });
      expect(wrapper.text()).toBe('');
      expect(wrapper.find('button').exists()).toBe(false);
    }
  );

  it('preserves the previous reaction and alerts when the provider fails', async () => {
    MessageApi.react.mockRejectedValue(new Error('provider failed'));
    const wrapper = render({
      reactions: { business: { emoji: '👍', userName: 'Elena' } },
    });
    const picker = render({ pickerOnly: true });
    await picker.get('button').trigger('click');
    await flushPromises();
    expect(wrapper.get('[data-message-reactions]').text()).toBe('👍');
    expect(useAlert).toHaveBeenCalled();
    expect(picker.emitted('selected')).toBeUndefined();
  });
});
