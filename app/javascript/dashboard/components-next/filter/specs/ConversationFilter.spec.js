import { flushPromises, mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import ConversationFilter from '../ConversationFilter.vue';

vi.mock('../provider.js', () => ({
  useConversationFilterContext: () => ({ attributeFilterTypes: [] }),
}));

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] });
});

afterEach(() => {
  vi.useRealTimers();
});

it('keeps the conversation filter open while a teleported picker is used and closes on an outside click', async () => {
  const wrapper = mount(ConversationFilter, {
    props: { modelValue: [] },
    attachTo: document.body,
    global: { plugins: [createStore({})] },
  });
  const menu = document.createElement('div');
  menu.setAttribute('data-dropdown-menu', '');
  const option = document.createElement('button');
  menu.append(option);
  document.body.append(menu);
  const outside = document.createElement('button');
  document.body.append(outside);
  try {
    await flushPromises();
    option.dispatchEvent(new Event('pointerdown', { bubbles: true }));
    option.dispatchEvent(new MouseEvent('click', { bubbles: true, detail: 1 }));
    await flushPromises();
    expect(wrapper.emitted('close')).toBeUndefined();

    // VueUse releases its same-turn click guard in a zero-delay timer.
    await vi.advanceTimersByTimeAsync(0);
    outside.dispatchEvent(new Event('pointerdown', { bubbles: true }));
    outside.dispatchEvent(
      new MouseEvent('click', { bubbles: true, detail: 1 })
    );
    await flushPromises();
    expect(wrapper.emitted('close')).toHaveLength(1);
  } finally {
    wrapper.unmount();
    menu.remove();
    outside.remove();
  }
});
