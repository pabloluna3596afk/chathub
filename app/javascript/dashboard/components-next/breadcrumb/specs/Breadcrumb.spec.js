import { mount, flushPromises } from '@vue/test-utils';
import Breadcrumb from '../Breadcrumb.vue';

const items = [
  { label: 'Campaigns', routeName: 'campaigns' },
  { label: 'Audience', routeName: 'audience' },
  { label: 'A long campaign name' },
];

describe('Breadcrumb', () => {
  it('keeps the immediate parent event and original index on mobile', async () => {
    const wrapper = mount(Breadcrumb, { props: { items } });
    await wrapper.get('div.md\\:hidden button').trigger('click');
    expect(wrapper.emitted('click')).toEqual([[items[1], 1]]);
    expect(wrapper.get('div.md\\:hidden [aria-current="page"]').text()).toBe(
      items[2].label
    );
    wrapper.unmount();
  });

  it('collapses overflowing desktop paths without changing the destination index', async () => {
    const wrapper = mount(Breadcrumb, { props: { items } });
    Object.defineProperty(wrapper.get('ol').element, 'scrollWidth', {
      configurable: true,
      value: 600,
    });
    Object.defineProperty(wrapper.get('ol').element, 'clientWidth', {
      configurable: true,
      value: 200,
    });
    const updated = items.map(item => ({ ...item }));
    await wrapper.setProps({ items: updated });
    await flushPromises();
    expect(wrapper.findAll('ol li')).toHaveLength(2);
    expect(wrapper.get('ol').text()).toContain('…');
    await wrapper.get('ol button').trigger('click');
    expect(wrapper.emitted('click')[0]).toEqual([updated[0], 0]);
    wrapper.unmount();
  });

  it('has no back action for a root page', () => {
    const wrapper = mount(Breadcrumb, {
      props: { items: [{ label: 'Campaigns' }] },
    });
    expect(wrapper.findAll('button')).toHaveLength(0);
    wrapper.unmount();
  });
});
