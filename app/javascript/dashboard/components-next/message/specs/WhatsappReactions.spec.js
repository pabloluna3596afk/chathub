import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import WhatsappReactions from '../WhatsappReactions.vue';
import MessageApi from 'dashboard/api/inbox/message';
import { useAlert } from 'dashboard/composables';

vi.mock('dashboard/api/inbox/message', () => ({ default: { react: vi.fn() } }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
const render = props =>
  mount(WhatsappReactions, {
    props: { messageId: 7, conversationId: 3, ...props },
    global: {
      plugins: [createStore({ actions: { updateMessage: vi.fn() } })],
      stubs: {
        Popover: {
          template: '<div><slot /><slot name="content" /></div>',
          methods: { hide() {} },
        },
        EmojiIconPicker: {
          template:
            "<button data-full-emoji @click=\"$emit('select', { value: '👨‍👩‍👧‍👦' })\">family</button>",
        },
      },
    },
  });

describe('WhatsApp reactions', () => {
  it('shows the approved shortcuts and preserves a full family emoji', async () => {
    const wrapper = render();
    expect(wrapper.findAll('button').length).toBe(7);
    expect(wrapper.text()).toContain('👍');
    MessageApi.react.mockResolvedValue({ data: { reaction_only: true } });
    await wrapper.findAll('button').at(-1).trigger('click');
    await wrapper.get('[data-full-emoji]').trigger('click');
    await flushPromises();
    expect(MessageApi.react).toHaveBeenCalledWith(3, 7, '👨‍👩‍👧‍👦');
    expect(wrapper.emitted('selected')).toHaveLength(1);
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
  });

  it('explains eligibility in the existing message menu', () => {
    const wrapper = render({ pickerOnly: true, unavailableReason: 'WINDOW' });
    expect(wrapper.find('[data-reaction-unavailable]').exists()).toBe(true);
    expect(wrapper.find('button').exists()).toBe(false);
  });

  it('preserves the previous reaction and alerts when the provider fails', async () => {
    MessageApi.react.mockRejectedValue(new Error('provider failed'));
    const wrapper = render({
      reactions: { business: { emoji: '👍', userName: 'Elena' } },
    });
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(wrapper.get('[data-message-reactions]').text()).toBe('👍');
    expect(useAlert).toHaveBeenCalled();
    expect(wrapper.emitted('selected')).toBeUndefined();
  });
});
