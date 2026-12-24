import { mount } from '@vue/test-utils';
import ContextMenu from '../ContextMenu.vue';

describe('context menu with touch conversation preview', () => {
  let wrapper;
  let originalState;
  beforeEach(() => {
    originalState = window.history.state;
    vi.spyOn(window.history, 'back').mockImplementation(() => {});
    HTMLDialogElement.prototype.showModal = vi.fn(function showModal() {
      this.setAttribute('open', '');
    });
    HTMLDialogElement.prototype.close = vi.fn(function close() {
      this.removeAttribute('open');
    });
  });
  afterEach(() => {
    wrapper?.unmount();
    window.history.replaceState(originalState, '');
    vi.restoreAllMocks();
  });
  const render = preview =>
    mount(ContextMenu, {
      attachTo: document.body,
      props: { preview, label: 'Conversation preview' },
      slots: {
        preview: '<div role="button" tabindex="0">Conversation</div>',
        default: '<button>Existing action</button>',
      },
      global: {
        stubs: { TeleportWithDirection: { template: '<div><slot /></div>' } },
      },
    });

  it('keeps the existing menu slot beneath a modal preview and focuses inside', async () => {
    wrapper = render(true);
    await wrapper.vm.$nextTick();
    expect(wrapper.find('dialog').attributes('open')).toBeDefined();
    expect(wrapper.text()).toContain('Existing action');
    expect(document.activeElement.textContent).toBe('Conversation');
    expect(window.history.state.conversationPreview).toBeDefined();
    const closing = wrapper.vm.close();
    expect(window.history.back).toHaveBeenCalledTimes(1);
    window.dispatchEvent(new PopStateEvent('popstate'));
    await closing;
    expect(wrapper.emitted('close')).toHaveLength(1);
  });

  it('closes on browser Back without navigating back a second time', () => {
    wrapper = render(true);
    window.history.replaceState(originalState, '');
    window.dispatchEvent(new PopStateEvent('popstate'));
    expect(wrapper.emitted('close')).toHaveLength(1);
    expect(window.history.back).not.toHaveBeenCalled();
  });

  it('leaves desktop context menus on their existing path', () => {
    wrapper = render(false);
    expect(wrapper.find('dialog').exists()).toBe(false);
    expect(wrapper.text()).toContain('Existing action');
    expect(window.history.state).toEqual(originalState);
  });
});
