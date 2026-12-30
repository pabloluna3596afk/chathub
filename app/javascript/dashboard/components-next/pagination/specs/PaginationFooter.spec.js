import { mount } from '@vue/test-utils';
import PaginationFooter from '../PaginationFooter.vue';

describe('PaginationFooter', () => {
  it.each([0, 1, 16])(
    'shows only the total for %s items on a single page',
    totalItems => {
      const wrapper = mount(PaginationFooter, {
        props: { currentPage: 1, totalItems },
      });
      expect(wrapper.findAll('button')).toHaveLength(0);
      expect(wrapper.get('span.sm\\:hidden').text()).toBe(String(totalItems));
      expect(wrapper.text()).not.toContain('CURRENT_PAGE_INFO');
      wrapper.unmount();
    }
  );

  it('reserves the shell controls and does not wrap the mobile navigation', async () => {
    const wrapper = mount(PaginationFooter, {
      props: { currentPage: 1, totalItems: 33 },
    });
    expect(wrapper.classes()).toContain('ps-16');
    expect(wrapper.classes()).not.toContain('flex-col');
    expect(wrapper.classes()).toContain(
      'pe-[var(--pagination-inline-clearance,1rem)]'
    );
    expect(wrapper.get('button').classes()).toContain('max-sm:hidden');
    await wrapper.findAll('button')[2].trigger('click');
    expect(wrapper.emitted('update:currentPage')).toEqual([[2]]);
    wrapper.unmount();
  });
});
