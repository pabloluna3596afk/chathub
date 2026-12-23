import { mount } from '@vue/test-utils';
import TabBar from './TabBar.vue';

const tabs = [
  { id: 'open', label: 'Open', controls: 'open-panel' },
  { id: 'won', label: 'Won', controls: 'won-panel' },
  { id: 'lost', label: 'Lost', controls: 'lost-panel' },
];

describe('TabBar', () => {
  it.each([
    ['ArrowRight', 0, 1],
    ['ArrowLeft', 0, 2],
    ['Home', 2, 0],
    ['End', 0, 2],
  ])(
    'moves focus with %s and emits the requested tab',
    async (key, initial, next) => {
      const wrapper = mount(TabBar, {
        attachTo: document.body,
        props: { tabs, tabListLabel: 'Sale status', initialActiveTab: initial },
      });
      try {
        expect(wrapper.get('[role="tablist"]').attributes('aria-label')).toBe(
          'Sale status'
        );
        const buttons = wrapper.findAll('[role="tab"]');
        expect(buttons[initial].attributes('tabindex')).toBe('0');
        await buttons[initial].trigger('keydown', { key });
        expect(wrapper.emitted('tabChanged')).toEqual([[tabs[next]]]);
        expect(document.activeElement).toBe(buttons[next].element);
        await wrapper.setProps({ initialActiveTab: next });
        expect(buttons[next].attributes('aria-selected')).toBe('true');
        expect(buttons[next].attributes('aria-controls')).toBe(
          tabs[next].controls
        );
        expect(buttons[next].attributes('tabindex')).toBe('0');
      } finally {
        wrapper.unmount();
      }
    }
  );

  it('preserves unlabelled consumers and emits clicks without inventing tab semantics', async () => {
    const wrapper = mount(TabBar, { props: { tabs } });
    expect(wrapper.find('[role="tablist"]').exists()).toBe(false);
    await wrapper.findAll('button')[1].trigger('click');
    expect(wrapper.emitted('tabChanged')).toEqual([[tabs[1]]]);
    wrapper.unmount();
  });
});
