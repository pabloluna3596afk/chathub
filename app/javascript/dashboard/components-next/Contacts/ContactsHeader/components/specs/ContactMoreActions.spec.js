import { mount } from '@vue/test-utils';
import ContactMoreActions from '../ContactMoreActions.vue';

vi.mock('dashboard/composables/usePolicy', () => ({
  usePolicy: () => ({ checkPermissions: () => true }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ isCloudFeatureEnabled: () => true }),
}));

it('closes contact actions with Escape and restores focus', async () => {
  const wrapper = mount(ContactMoreActions, {
    attachTo: document.body,
    global: {
      stubs: { DropdownMenu: true },
      directives: { 'on-clickaway': {} },
    },
  });
  const button = wrapper.get('button');
  expect(button.attributes('aria-label')).toBeTruthy();
  await button.trigger('click');
  expect(button.attributes('aria-expanded')).toBe('true');
  window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
  await wrapper.vm.$nextTick();
  await wrapper.vm.$nextTick();
  expect(button.attributes('aria-expanded')).toBe('false');
  expect(document.activeElement).toBe(button.element);
  wrapper.unmount();
});
