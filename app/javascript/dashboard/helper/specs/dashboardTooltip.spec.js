import { mount, flushPromises } from '@vue/test-utils';
import { ref, nextTick } from 'vue';
import tooltip from '../conversationTooltip';
import { installNativeTitleTooltip } from '../nativeTitleTooltip';

describe('dashboard tooltip with Floating Vue', () => {
  let dispose;
  let wrapper;

  beforeEach(() => {
    vi.useFakeTimers();
    dispose = installNativeTitleTooltip();
  });

  afterEach(async () => {
    dispose();
    wrapper?.unmount();
    await nextTick();
    vi.clearAllTimers();
    vi.useRealTimers();
  });

  it('renders one literal tooltip, keeps the current title and removes the popper on exit', async () => {
    const title = ref('Initial');
    wrapper = mount(
      {
        directives: { tooltip },
        setup: () => ({ title }),
        template:
          '<button :title="title" v-tooltip="\'<b>Archive</b>\'"><svg /></button>',
      },
      { attachTo: document.body }
    );
    await wrapper.trigger('pointerover');
    await vi.advanceTimersByTimeAsync(300);
    await flushPromises();
    const poppers = document.querySelectorAll('.v-popper__popper');
    expect(poppers).toHaveLength(1);
    expect(poppers[0].textContent).toBe('<b>Archive</b>');
    expect(poppers[0].querySelector('b')).toBeNull();
    expect(poppers[0].className).toContain('!bg-n-black');
    expect(wrapper.element.hasAttribute('title')).toBe(false);
    expect(wrapper.element.getAttribute('aria-label')).toBe('Initial');
    title.value = 'Updated';
    await nextTick();
    await flushPromises();
    expect(wrapper.element.hasAttribute('title')).toBe(false);
    await wrapper.trigger('pointerout');
    await vi.advanceTimersByTimeAsync(50);
    expect(wrapper.element.title).toBe('Updated');
    expect(document.querySelector('.v-popper__popper')).toBeNull();
  });

  it('removes the floating node when Vue unmounts an active target', async () => {
    const shown = ref(true);
    wrapper = mount(
      {
        directives: { tooltip },
        setup: () => ({ shown }),
        template:
          '<div><button v-if="shown" v-tooltip="\'Archive\'"><svg /></button></div>',
      },
      { attachTo: document.body }
    );
    await wrapper.get('button').trigger('pointerover');
    await vi.advanceTimersByTimeAsync(300);
    expect(document.querySelectorAll('.v-popper__popper')).toHaveLength(1);
    shown.value = false;
    await nextTick();
    await flushPromises();
    await vi.advanceTimersByTimeAsync(50);
    expect(document.querySelector('.v-popper__popper')).toBeNull();
  });

  it.each(['native', 'directive'])(
    'refreshes an open %s tooltip when Vue changes its value',
    async mode => {
      const content = ref('Initial');
      wrapper = mount(
        {
          directives: { tooltip },
          setup: () => ({ content }),
          template:
            mode === 'native'
              ? '<button :title="content"><svg /></button>'
              : '<button v-tooltip="content"><svg /></button>',
        },
        { attachTo: document.body }
      );
      await wrapper.trigger('pointerover');
      await vi.advanceTimersByTimeAsync(300);
      expect(document.querySelector('.v-popper__popper').textContent).toBe(
        'Initial'
      );
      content.value = 'Updated';
      await nextTick();
      await flushPromises();
      expect(document.querySelector('.v-popper__popper').textContent).toBe(
        'Updated'
      );
    }
  );
});
