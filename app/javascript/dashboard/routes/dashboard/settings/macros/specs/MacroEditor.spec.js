import { mount, flushPromises } from '@vue/test-utils';
import { createRouter, createMemoryHistory } from 'vue-router';
import { createStore } from 'vuex';
import { ref } from 'vue';
import MacroEditor from '../MacroEditor.vue';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useMacros', () => ({
  useMacros: () => ({ getMacroDropdownValues: () => [] }),
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: ref(true) }),
}));
vi.mock('dashboard/composables/useStatusLabel', () => ({
  useStatusLabel: () => ({ getResolveConversationPhrase: () => 'Resolve' }),
}));
vi.mock('../MacroForm.vue', () => ({
  default: {
    name: 'MacroForm',
    props: ['macroData'],
    emits: ['submit'],
    template: '<div />',
  },
}));
vi.mock('dashboard/components-next/dialog/Dialog.vue', () => ({
  default: {
    name: 'Dialog',
    emits: ['confirm', 'close'],
    setup(_, { expose }) {
      const shown = ref(false);
      expose({
        open: () => {
          shown.value = true;
        },
        close: () => {
          shown.value = false;
        },
      });
      return { shown };
    },
    template:
      '<div v-if="shown"><button data-test="keep" @click="$emit(\'close\')" /><button data-test="discard" @click="$emit(\'confirm\')" /></div>',
  },
}));

describe('unsaved macro navigation', () => {
  let router;
  let wrapper;
  let dispatch;

  beforeEach(async () => {
    const store = createStore({
      getters: {
        'macros/getUIFlags': () => ({ isFetchingItem: false }),
        'macros/getMacro': () => id => ({
          id,
          name: 'Saved macro',
          visibility: 'global',
          actions: [],
        }),
      },
    });
    dispatch = vi.spyOn(store, 'dispatch').mockResolvedValue();
    router = createRouter({
      history: createMemoryHistory(),
      routes: [
        { path: '/macros/new', name: 'new', component: MacroEditor },
        { path: '/macros/:macroId', name: 'edit', component: MacroEditor },
        {
          path: '/macros',
          name: 'macros_wrapper',
          component: { template: '<div />' },
        },
      ],
    });
    await router.push('/macros/new');
    await router.isReady();
    wrapper = mount(
      { template: '<RouterView />' },
      { global: { plugins: [store, router] } }
    );
    await flushPromises();
  });

  afterEach(() => wrapper.unmount());

  it('leaves a pristine macro without a prompt', async () => {
    await router.push('/macros');
    expect(router.currentRoute.value.path).toBe('/macros');
  });

  it('does not warn after undoing name, folder and action changes', async () => {
    const macro = wrapper
      .getComponent({ name: 'MacroForm' })
      .props('macroData');
    macro.name = 'Temporary';
    macro.folder = 'Temporary';
    macro.actions.push({
      action_name: 'send_message',
      action_params: ['Hello'],
    });
    await flushPromises();
    macro.name = '';
    macro.folder = '';
    macro.actions.pop();
    await flushPromises();
    const event = new Event('beforeunload', { cancelable: true });
    window.dispatchEvent(event);
    expect(event.defaultPrevented).toBe(false);
    await router.push('/macros');
    expect(router.currentRoute.value.path).toBe('/macros');
  });

  it('keeps name, folder and actions when cancelling, and leaves only after discard', async () => {
    const macro = wrapper
      .findComponent({ name: 'MacroForm' })
      .props('macroData');
    macro.name = 'Confirmar cita de laboratorio';
    macro.folder = 'Laboratorio';
    macro.actions.push({
      action_name: 'send_message',
      action_params: ['Hola'],
    });
    const navigation = router.push('/macros');
    await flushPromises();
    expect(router.currentRoute.value.path).toBe('/macros/new');
    await wrapper.find('[data-test="keep"]').trigger('click');
    await navigation;
    expect(macro.name).toBe('Confirmar cita de laboratorio');
    expect(macro.folder).toBe('Laboratorio');
    expect(macro.actions).toHaveLength(2);
    const discard = router.push('/macros');
    await flushPromises();
    await wrapper.find('[data-test="discard"]').trigger('click');
    await discard;
    expect(router.currentRoute.value.path).toBe('/macros');
  });

  it('guards switching between macro records and initializes the accepted target cleanly', async () => {
    const form = wrapper.findComponent({ name: 'MacroForm' });
    form.props('macroData').name = 'Unsaved';
    const navigation = router.push('/macros/42');
    await flushPromises();
    expect(router.currentRoute.value.path).toBe('/macros/new');
    await wrapper.find('[data-test="discard"]').trigger('click');
    await navigation;
    await flushPromises();
    expect(form.props('macroData').name).toBe('Saved macro');
    await router.push('/macros');
    expect(router.currentRoute.value.path).toBe('/macros');
  });

  it('clears the saved baseline only after a successful request', async () => {
    const form = wrapper.findComponent({ name: 'MacroForm' });
    form.props('macroData').name = 'Save me';
    form.vm.$emit('submit', form.props('macroData'));
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith(
      'macros/create',
      expect.objectContaining({ name: 'Save me' })
    );
    expect(router.currentRoute.value.path).toBe('/macros');
  });

  it('retains the dirty state after a rejected save and warns on reload', async () => {
    dispatch.mockRejectedValueOnce(new Error('Failed'));
    const form = wrapper.findComponent({ name: 'MacroForm' });
    form.props('macroData').name = 'Retry me';
    form.vm.$emit('submit', form.props('macroData'));
    await flushPromises();
    const event = new Event('beforeunload', { cancelable: true });
    window.dispatchEvent(event);
    expect(event.defaultPrevented).toBe(true);
    const navigation = router.push('/macros');
    await flushPromises();
    expect(wrapper.find('[data-test="keep"]').exists()).toBe(true);
    await wrapper.find('[data-test="keep"]').trigger('click');
    await navigation;
    expect(router.currentRoute.value.path).toBe('/macros/new');
  });
});
