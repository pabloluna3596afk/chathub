import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import { createMemoryHistory, createRouter } from 'vue-router';
import UnsavedChangesGuard from './UnsavedChangesGuard.vue';
import CampaignsPageRouteView from 'dashboard/routes/dashboard/campaigns/pages/CampaignsPageRouteView.vue';

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(false),
  useStore: () => ({ dispatch: vi.fn() }),
}));

describe('shared unsaved changes guard', () => {
  let router;
  let wrapper;
  let dirty;

  beforeEach(async () => {
    HTMLDialogElement.prototype.showModal = vi.fn(function showModal() {
      this.setAttribute('open', '');
    });
    HTMLDialogElement.prototype.close = vi.fn(function close() {
      this.removeAttribute('open');
    });
    dirty = ref(false);
    router = createRouter({
      history: createMemoryHistory(),
      routes: [
        { path: '/edit/:id', component: UnsavedChangesGuard },
        { path: '/other', component: { template: '<div />' } },
      ],
    });
    await router.push('/edit/1');
    wrapper = mount(
      {
        setup: () => ({ dirty }),
        template: '<RouterView :has-unsaved-changes="dirty" />',
      },
      { global: { plugins: [router], stubs: { teleport: true } } }
    );
  });

  afterEach(() => wrapper.unmount());

  it('keeps the exit guard when the cached campaign form switches from creating to editing', async () => {
    wrapper.unmount();
    const form = {
      components: { UnsavedChangesGuard },
      setup: () => ({ dirty }),
      template:
        '<UnsavedChangesGuard :has-unsaved-changes="dirty" @discard="dirty = false" />',
    };
    router = createRouter({
      history: createMemoryHistory(),
      routes: [
        {
          path: '/campaigns',
          component: CampaignsPageRouteView,
          children: [
            { path: '', name: 'list', component: { template: '<div />' } },
            { path: 'new', name: 'new', component: form },
            { path: 'edit/:id', name: 'edit', component: form },
          ],
        },
      ],
    });
    await router.push('/campaigns/new');
    wrapper = mount(
      { template: '<RouterView />' },
      { global: { plugins: [router], stubs: { teleport: true } } }
    );
    dirty.value = true;
    await flushPromises();
    const leaveCreation = router.push('/campaigns');
    await flushPromises();
    await wrapper.get('dialog[open] form').trigger('submit');
    await leaveCreation;
    await router.push('/campaigns/edit/1');
    dirty.value = true;
    await flushPromises();
    const leaveEdition = router.push('/campaigns');
    await flushPromises();
    expect(router.currentRoute.value.path).toBe('/campaigns/edit/1');
    await wrapper.get('dialog[open] form').trigger('submit');
    await leaveEdition;
    expect(router.currentRoute.value.path).toBe('/campaigns');
    expect(dirty.value).toBe(false);
  });

  it('does not warn when pristine or when the change has been undone', async () => {
    dirty.value = true;
    await flushPromises();
    dirty.value = false;
    await flushPromises();
    const event = new Event('beforeunload', { cancelable: true });
    window.dispatchEvent(event);
    expect(event.defaultPrevented).toBe(false);
    await router.push('/other');
    expect(router.currentRoute.value.path).toBe('/other');
  });

  it.each(['/other', '/edit/2'])(
    'guards navigation to %s and preserves the current route when cancelled',
    async target => {
      dirty.value = true;
      await flushPromises();
      const navigation = router.push(target);
      await flushPromises();
      expect(router.currentRoute.value.path).toBe('/edit/1');
      expect(wrapper.get('dialog').attributes('open')).toBeDefined();
      await wrapper.get('button[type="button"]').trigger('click');
      await navigation;
      expect(router.currentRoute.value.path).toBe('/edit/1');
      const guard = wrapper.getComponent(UnsavedChangesGuard);
      expect(guard.emitted('discard')).toBeUndefined();
      const discard = router.push(target);
      await flushPromises();
      await wrapper.get('form').trigger('submit');
      await discard;
      expect(guard.emitted('discard')).toHaveLength(1);
      expect(router.currentRoute.value.path).toBe(target);
    }
  );

  it('warns before reload and resolves an outstanding leave request on unmount', async () => {
    dirty.value = true;
    await flushPromises();
    const event = new Event('beforeunload', { cancelable: true });
    window.dispatchEvent(event);
    expect(event.defaultPrevented).toBe(true);
    const guard = wrapper.getComponent(UnsavedChangesGuard);
    const pending = guard.vm.requestLeave();
    expect(guard.vm.requestLeave()).toBe(false);
    wrapper.unmount();
    expect(await pending).toBe(false);
  });

  it('keeps editing when the confirmation itself is dismissed with Escape', async () => {
    dirty.value = true;
    await flushPromises();
    const pending = wrapper.getComponent(UnsavedChangesGuard).vm.requestLeave();
    await flushPromises();
    await wrapper.get('dialog').trigger('cancel');
    expect(await pending).toBe(false);
    expect(router.currentRoute.value.path).toBe('/edit/1');
  });
});
