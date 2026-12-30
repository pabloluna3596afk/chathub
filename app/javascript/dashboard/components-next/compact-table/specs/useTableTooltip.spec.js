import { mount } from '@vue/test-utils';
import { createTooltip, destroyTooltip } from 'floating-vue';
import { useTableTooltip } from '../useTableTooltip';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

vi.mock('floating-vue', () => ({
  createTooltip: vi.fn(() => ({ show: vi.fn() })),
  destroyTooltip: vi.fn(),
}));

describe('table tooltip', () => {
  let wrapper;

  beforeEach(() => {
    vi.useFakeTimers();
    vi.stubGlobal(
      'matchMedia',
      vi.fn(() => ({ matches: true }))
    );
    wrapper = mount(
      {
        setup: () => ({ listeners: useTableTooltip() }),
        template:
          '<div v-on="listeners"><button data-tip="More actions">⋮</button></div>',
      },
      { attachTo: document.body }
    );
  });

  afterEach(() => {
    wrapper.unmount();
    vi.unstubAllGlobals();
    vi.useRealTimers();
  });

  it('shows the shared black tooltip after hovering', async () => {
    await wrapper.get('button').trigger('mouseover');
    vi.advanceTimersByTime(300);
    expect(createTooltip).toHaveBeenCalledWith(
      wrapper.get('button').element,
      expect.objectContaining({
        content: 'More actions',
        placement: 'bottom-start',
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      }),
      {}
    );
  });

  it('does not show a tooltip on touch devices', async () => {
    window.matchMedia.mockReturnValue({ matches: false });
    await wrapper.get('button').trigger('mouseover');
    vi.advanceTimersByTime(400);
    expect(createTooltip).not.toHaveBeenCalled();
  });

  it.each(['mousedown', 'keydown', 'mouseleave', 'wheel'])(
    'cancels a pending tooltip on %s',
    async event => {
      await wrapper.get('button').trigger('mouseover');
      await wrapper.trigger(event);
      vi.advanceTimersByTime(400);
      expect(createTooltip).not.toHaveBeenCalled();
    }
  );

  it.each(['mousedown', 'keydown'])(
    'dismisses a visible tooltip before a menu opens with %s',
    async event => {
      await wrapper.get('button').trigger('mouseover');
      vi.advanceTimersByTime(300);
      await wrapper.trigger(event);
      expect(destroyTooltip).toHaveBeenCalledWith(
        wrapper.get('button').element
      );
    }
  );
});
