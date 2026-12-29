import { mount } from '@vue/test-utils';
import SidebarUnreadBadge from '../SidebarUnreadBadge.vue';

const badge = props =>
  mount(SidebarUnreadBadge, { props }).find('[data-test-id]');

describe('SidebarUnreadBadge', () => {
  it('paints the danger tone red, as the Captain menu does when people wait', () => {
    expect(badge({ count: 3, tone: 'danger' }).classes()).toContain(
      '!bg-n-counter-danger'
    );
  });

  it('leaves the other tones grey', () => {
    ['default', 'urgent', 'attention'].forEach(tone =>
      expect(badge({ count: 3, tone }).classes()).not.toContain(
        '!bg-n-counter-danger'
      )
    );
  });
});
