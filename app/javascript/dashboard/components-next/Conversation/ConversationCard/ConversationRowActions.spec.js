import { mount } from '@vue/test-utils';
import ConversationRowActions from './ConversationRowActions.vue';

describe('conversation row actions', () => {
  it('keeps clicks inside the row and emits each action', async () => {
    const outerClick = vi.fn();
    const parent = mount({
      components: { ConversationRowActions },
      setup: () => ({ outerClick }),
      template: '<div @click="outerClick"><ConversationRowActions /></div>',
    });
    const wrapper = parent.findComponent(ConversationRowActions);
    const buttons = wrapper.findAll('button');
    await buttons[0].trigger('click');
    await buttons[1].trigger('click');
    await buttons[2].trigger('click');
    expect(wrapper.emitted('status')).toHaveLength(1);
    expect(wrapper.emitted('read')).toHaveLength(1);
    expect(wrapper.emitted('menu')).toHaveLength(1);
    expect(outerClick).not.toHaveBeenCalled();
    parent.unmount();
  });

  it('disables all controls while there is a bulk selection', () => {
    const wrapper = mount(ConversationRowActions, {
      props: { disabled: true },
    });
    expect(
      wrapper.findAll('button').every(button => button.element.disabled)
    ).toBe(true);
    wrapper.unmount();
  });

  it('names reopening and reading actions and exposes the open state', () => {
    const wrapper = mount(ConversationRowActions, {
      props: { resolved: true, unread: true, expanded: true },
    });
    const buttons = wrapper.findAll('button');
    expect(buttons[0].attributes('aria-label')).toBe(
      'CONVERSATION.CARD_CONTEXT_MENU.REOPEN'
    );
    expect(buttons[1].attributes('aria-label')).toBe(
      'CONVERSATION.CARD_CONTEXT_MENU.MARK_AS_READ'
    );
    expect(buttons[2].attributes('aria-expanded')).toBe('true');
    wrapper.unmount();
  });
});
