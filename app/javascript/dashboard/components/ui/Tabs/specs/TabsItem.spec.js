import { mount } from '@vue/test-utils';
import TabsItem from '../TabsItem.vue';

const mountItem = props =>
  mount(TabsItem, {
    props: { name: 'Passed', index: 0, ...props },
    global: {
      provide: { activeIndex: { value: 1 }, updateActiveIndex: vi.fn() },
    },
  });

describe('TabsItem', () => {
  it('paints the number red for the urgent tone', () => {
    const badge = mountItem({ count: 3, tone: 'urgent' }).find('div');

    expect(badge.classes()).toContain('bg-n-ruby-9');
    expect(badge.text()).toBe('3');
  });

  it('does not paint an urgent tab red when nothing waits', () => {
    const badge = mountItem({ count: 0, tone: 'urgent' }).find('div');

    expect(badge.classes()).not.toContain('bg-n-ruby-9');
  });

  it('keeps a long number inside the tab', () => {
    expect(mountItem({ count: 1500 }).find('div').text()).toBe('99+');
  });

  it('leaves out the number when asked', () => {
    expect(mountItem({ showBadge: false }).find('div').exists()).toBe(false);
  });
});
