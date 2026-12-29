import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import { ref } from 'vue';
import WhatsappReactions from '../WhatsappReactions.vue';
import MessageApi from 'dashboard/api/inbox/message';
import { useAlert } from 'dashboard/composables';

vi.mock('dashboard/api/inbox/message', () => ({ default: { react: vi.fn() } }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
const render = (props, provide = {}) =>
  mount(WhatsappReactions, {
    props: { messageId: 7, conversationId: 3, ...props },
    global: {
      provide,
      plugins: [createStore({ actions: { updateMessage: vi.fn() } })],
      stubs: {
        Popover: {
          template: '<div><slot /><slot name="content" /></div>',
          methods: { hide() {}, pin() {}, updatePosition() {} },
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

  it('shows only React on hover in a narrow chat and opens the same shortcuts after a click', async () => {
    const container = document.createElement('div');
    container.getBoundingClientRect = () => ({
      width: 149,
      height: 800,
      top: 0,
      bottom: 800,
      left: 568,
      right: 717,
    });
    const wrapper = render({ container });
    await flushPromises();
    expect(wrapper.findAll('button')).toHaveLength(1);
    expect(wrapper.find('[data-reaction-picker]').exists()).toBe(false);
    await wrapper.get('[data-reaction-trigger]').trigger('click');
    await flushPromises();
    expect(wrapper.findAll('button')).toHaveLength(7);
    expect(wrapper.find('[data-reaction-trigger]').exists()).toBe(false);
    wrapper.unmount();
  });

  it('uses only the visible chat when the contact panel overlays a wider message row', async () => {
    const container = document.createElement('div');
    container.getBoundingClientRect = () => ({
      width: 500,
      height: 60,
      top: 600,
      bottom: 660,
      left: 577,
      right: 1077,
    });
    const panel = document.createElement('div');
    panel.getBoundingClientRect = () => ({
      width: 383,
      height: 1000,
      top: 0,
      bottom: 1000,
      left: 717,
      right: 1100,
    });
    const wrapper = render({ container }, { conversationSidebar: ref(panel) });
    await flushPromises();
    expect(wrapper.findAll('button')).toHaveLength(1);
    expect(wrapper.find('[data-reaction-trigger]').exists()).toBe(true);
    wrapper.unmount();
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
