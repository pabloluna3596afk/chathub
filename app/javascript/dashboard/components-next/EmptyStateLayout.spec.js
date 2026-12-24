import { shallowMount } from '@vue/test-utils';
import EmptyStateLayout from './EmptyStateLayout.vue';

it('excludes illustrative controls from keyboard and accessibility interaction', () => {
  const wrapper = shallowMount(EmptyStateLayout, {
    props: { title: 'Artículos', subtitle: 'Crea tu primer artículo' },
    slots: { 'empty-state-item': '<button>Illustration</button>' },
  });
  expect(wrapper.get('[inert]').attributes('aria-hidden')).toBe('true');
  expect(wrapper.get('[inert] button').text()).toBe('Illustration');
  wrapper.unmount();
});
