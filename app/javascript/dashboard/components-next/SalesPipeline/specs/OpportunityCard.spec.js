import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import OpportunityCard from '../OpportunityCard.vue';
import messages from 'dashboard/i18n/locale/en/en.json';

const render = (opportunity = {}, selected = false) =>
  mount(OpportunityCard, {
    props: {
      selected,
      opportunity: {
        id: 7,
        contact: { id: 12, name: 'Ana Torres' },
        stage: { id: 2, kind: 'open' },
        amount: null,
        source: 'manual',
        ...opportunity,
      },
      stages: [{ id: 3, kind: 'open', name: 'Interested', color: 'iris' }],
    },
    global: {
      plugins: [
        createI18n({ legacy: false, locale: 'en', messages: { en: messages } }),
      ],
      stubs: {
        Avatar: true,
        ContextMenu: {
          name: 'ContextMenu',
          props: ['x', 'y'],
          template: '<div><slot /></div>',
        },
      },
      directives: { tooltip: {} },
    },
  });

describe('OpportunityCard', () => {
  it('leaves the closed movement label empty in the oldest movement order', async () => {
    const wrapper = render({
      stage: { id: 4, kind: 'won' },
      stageEnteredAt: Date.now() / 1000,
    });
    await wrapper.setProps({ sortOrder: 'oldest_movement' });
    expect(wrapper.get('time').text()).toBe('');
    expect(wrapper.text()).not.toContain('—');
  });

  it('offers delete only when authorized and delegates to the existing confirmation', async () => {
    const wrapper = render();
    await wrapper.get('[data-card-actions]').trigger('click');
    expect(wrapper.get('[data-sale-menu]').text()).not.toContain(
      messages.SALES_PIPELINE.DELETE
    );
    await wrapper.setProps({ canDelete: true });
    const deletion = wrapper
      .findAll('[data-sale-menu] button')
      .find(button => button.text() === messages.SALES_PIPELINE.DELETE);
    await deletion.trigger('click');
    expect(wrapper.emitted('action')[0][0]).toMatchObject({
      action: 'delete',
      opportunity: { id: 7 },
    });
  });
  it('opens details, escapes messages and removes the origin from the card', async () => {
    const wrapper = render({
      conversationDisplayId: 25,
      lastMessage: { content: '<script>unsafe</script>' },
    });
    await wrapper.get('[data-opportunity-open]').trigger('click');
    expect(wrapper.emitted('open')[0]).toEqual([7]);
    expect(wrapper.text()).toContain('<script>unsafe</script>');
    expect(wrapper.find('script').exists()).toBe(false);
    expect(wrapper.text()).not.toContain('Manual');
    await wrapper.get('[data-card-chat]').trigger('click');
    expect(wrapper.emitted('navigate')[0][0].conversationDisplayId).toBe(25);
    expect(wrapper.emitted('open')).toHaveLength(1);
    expect(wrapper.find('h3').element.parentElement.className).not.toContain(
      'pe-'
    );
  });
  it('keeps the agent after the actions in the footer when menus open', async () => {
    const wrapper = render({
      amount: '0.00',
      stageEnteredAt: Date.now() / 1000,
      assignee: { id: 3, name: 'Diego' },
    });
    const agent = wrapper.get('[data-card-assignee]').element;
    const parent = agent.parentElement;
    expect(
      wrapper.findAllComponents({ name: 'Avatar' }).map(c => c.props('size'))
    ).toEqual([24, 18]);
    expect(agent.getAttribute('aria-label')).toBe('Diego');
    expect(wrapper.text()).toContain('$0.00');
    expect(wrapper.text()).toContain('Today');
    await wrapper.get('[data-card-actions]').trigger('click');
    expect(wrapper.get('[data-card-assignee]').element).toBe(agent);
    expect(agent.parentElement).toBe(parent);
    expect(parent.lastElementChild).toBe(agent);
    expect(wrapper.get('[data-card-actions]').attributes('aria-expanded')).toBe(
      'true'
    );
    expect(
      wrapper.get('[data-card-actions]').element.parentElement.className
    ).toContain('!opacity-100');
    expect(wrapper.find('[title]').exists()).toBe(false);
  });
  it('opens the same menu on right click at the pointer and dispatches stage and closure actions', async () => {
    const wrapper = render({ conversationDisplayId: 25 });
    const event = new MouseEvent('contextmenu', {
      clientX: 140,
      clientY: 210,
      cancelable: true,
    });
    wrapper.get('article').element.dispatchEvent(event);
    await wrapper.vm.$nextTick();
    expect(event.defaultPrevented).toBe(true);
    expect(
      wrapper.findComponent({ name: 'ContextMenu' }).props()
    ).toMatchObject({ x: 140, y: 210 });
    const labels = wrapper
      .findAll('[data-sale-menu] button')
      .map(b => b.text());
    expect(labels).toEqual([
      'Open chat',
      messages.SALES_PIPELINE.OPEN_CONTACT,
      'Interested',
      messages.SALES_PIPELINE.CARD_WIN,
      messages.SALES_PIPELINE.CARD_LOSE,
    ]);
    const loss = wrapper.findAll('[data-sale-menu] button').at(-1);
    expect(loss.classes()).toContain('!text-n-ruby-11');
    await loss.trigger('click');
    expect(wrapper.emitted('action')[0][0].action).toBe('lose');
    expect(wrapper.find('[data-sale-menu]').exists()).toBe(false);
  });
  it('has no agent or chat without either association; uses neutral selection and a touch action', () => {
    const wrapper = render({}, true);
    expect(wrapper.find('[data-card-assignee]').exists()).toBe(false);
    expect(wrapper.find('[data-card-chat]').exists()).toBe(false);
    expect(wrapper.get('article').classes()).toContain('!bg-n-slate-4');
    expect(
      wrapper.get('[data-card-actions]').element.parentElement.className
    ).toContain('[@media(hover:none)]:opacity-100');
    expect(wrapper.text()).not.toContain(messages.SALES_PIPELINE.NO_AMOUNT);
  });
  it.each([null, undefined])(
    'never turns amber when the stage has no stale alert (%s)',
    staleAfterDays => {
      const wrapper = render({
        stageEnteredAt: Date.now() / 1000 - 90 * 86400,
        stage: { id: 2, kind: 'open', staleAfterDays },
      });
      expect(wrapper.get('time').classes()).not.toContain('text-n-amber-12');
    }
  );
  it('uses the stage threshold and never marks closed sales stale; preserves reopen', async () => {
    const wrapper = render({
      stageEnteredAt: Date.now() / 1000 - 8 * 86400,
      stage: { id: 2, kind: 'open', staleAfterDays: 5 },
    });
    expect(wrapper.get('time').classes()).toContain('text-n-amber-12');
    await wrapper.setProps({
      opportunity: {
        ...wrapper.props('opportunity'),
        stage: { id: 4, kind: 'won', staleAfterDays: 2 },
      },
    });
    expect(wrapper.get('time').classes()).not.toContain('text-n-amber-12');
    await wrapper.get('[data-card-actions]').trigger('click');
    expect(wrapper.get('[data-sale-menu]').text()).toContain('Reopen');
    expect(wrapper.get('[data-sale-menu]').text()).not.toContain(
      'Mark as lost'
    );
  });
});
