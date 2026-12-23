import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import SidebarGroupHeader from '../SidebarGroupHeader.vue';

vi.mock('dashboard/composables/store.js', () => ({
  useMapGetter: () => ref(0),
}));
vi.mock('vue-router', () => ({
  useRouter: () => ({ resolve: () => ({ href: '/settings' }) }),
}));

it('exposes disclosure state, supports Space and Enter, and retains modified links', async () => {
  const wrapper = mount(SidebarGroupHeader, {
    props: {
      to: '/settings',
      label: 'Ajustes',
      expandable: true,
      controlsId: 'settings-items',
      isExpanded: false,
    },
  });
  const trigger = wrapper.get('[role="button"]');
  expect(trigger.attributes('aria-expanded')).toBe('false');
  expect(trigger.attributes('aria-controls')).toBe('settings-items');
  await trigger.trigger('keydown', { key: ' ' });
  await trigger.trigger('keydown', { key: 'Enter' });
  expect(wrapper.emitted('toggle')).toHaveLength(2);
  await trigger.trigger('click', { ctrlKey: true });
  expect(wrapper.emitted('toggle')).toHaveLength(2);
  await wrapper.setProps({ isExpanded: true });
  expect(trigger.attributes('aria-expanded')).toBe('true');
  wrapper.unmount();
});
