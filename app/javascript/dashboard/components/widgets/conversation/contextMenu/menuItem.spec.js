import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import MenuItem from './menuItem.vue';

describe('chat menu destructive variant', () => {
  it.each([
    [true, 'i-lucide-trash'],
    [true, 'delete'],
    [false, 'i-lucide-trash'],
    [false, 'delete'],
  ])(
    'keeps ruby text, icon and interactive states (polished %s, icon %s)',
    async (polished, icon) => {
      const onClick = vi.fn();
      const wrapper = mount(MenuItem, {
        props: { option: { label: 'Delete', icon }, variant: 'destructive' },
        attrs: { onClick },
        global: {
          provide: { polishedConversationMenu: ref(polished) },
          stubs: { 'fluent-icon': { template: '<svg />' } },
        },
      });
      const button = wrapper.get('button');
      expect(button.classes()).toEqual(
        expect.arrayContaining([
          '!text-n-ruby-11',
          'hover:!text-n-ruby-11',
          'focus-visible:!text-n-ruby-11',
          'hover:!bg-n-ruby-9/10',
          'focus-visible:!bg-n-ruby-9/10',
          'focus-visible:!ring-n-ruby-8',
        ])
      );
      expect(button.classes()).not.toContain('hover:!text-n-slate-12');
      expect(button.classes()).not.toContain('hover:bg-[rgba(0,0,0,0.08)]');
      expect(button.classes()).toContain('dark:hover:!bg-n-ruby-9/20');
      expect(button.classes()).toContain('dark:focus-visible:!bg-n-ruby-9/20');
      expect(
        wrapper.find(icon.startsWith('i-') ? '.i-lucide-trash' : 'svg').exists()
      ).toBe(true);
      expect(wrapper.get('.menu-label').text()).toBe('Delete');
      await button.trigger('click');
      expect(onClick).toHaveBeenCalledOnce();
      wrapper.unmount();
    }
  );

  it('sets row and label typography explicitly without truncating chat labels', () => {
    const wrapper = mount(MenuItem, {
      props: {
        option: { label: 'Copy conversation link', icon: 'i-lucide-link' },
        variant: 'icon',
      },
      global: { provide: { polishedConversationMenu: ref(true) } },
    });
    const label = wrapper.get('.menu-label');
    expect(label.classes()).toEqual(
      expect.arrayContaining([
        'text-[0.8125rem]',
        'leading-4',
        'font-normal',
        'whitespace-nowrap',
      ])
    );
    expect(label.classes()).not.toContain('truncate');
    expect(wrapper.get('button').classes()).not.toContain('menu');
    wrapper.unmount();
  });

  it('keeps ordinary icon actions neutral', () => {
    const wrapper = mount(MenuItem, {
      props: {
        option: { label: 'Copy', icon: 'i-lucide-copy' },
        variant: 'icon',
      },
      global: { provide: { polishedConversationMenu: ref(true) } },
    });
    expect(wrapper.get('button').classes()).toContain(
      'hover:bg-[rgba(0,0,0,0.08)]'
    );
    expect(wrapper.get('button').classes()).not.toContain('!text-n-ruby-11');
    expect(wrapper.find('.i-lucide-copy').exists()).toBe(true);
    wrapper.unmount();
  });
});
