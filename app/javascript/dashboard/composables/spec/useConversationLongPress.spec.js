import { defineComponent } from 'vue';
import { mount } from '@vue/test-utils';
import { useConversationLongPress } from '../useConversationLongPress';

describe('conversation long press', () => {
  let wrapper;
  let open;
  let disabled;
  const pointer = (type, x = 20, y = 20, pointerType = 'touch') => {
    const event = new MouseEvent(type, {
      bubbles: true,
      cancelable: true,
      clientX: x,
      clientY: y,
    });
    Object.defineProperty(event, 'pointerType', { value: pointerType });
    wrapper.element.dispatchEvent(event);
    return event;
  };
  beforeEach(() => {
    vi.useFakeTimers();
    disabled = false;
    open = vi.fn();
    wrapper = mount(
      defineComponent({
        setup() {
          return { gesture: useConversationLongPress(open, () => disabled) };
        },
        template:
          '<button @pointerdown="gesture.onPointerDown" @pointermove="gesture.onPointerMove" @contextmenu="gesture.onContextMenu" />',
      }),
      { attachTo: document.body }
    );
  });
  afterEach(() => {
    wrapper.unmount();
    vi.useRealTimers();
  });

  it('keeps a short tap as an ordinary click', async () => {
    pointer('pointerdown');
    await vi.advanceTimersByTimeAsync(150);
    pointer('pointerup');
    await vi.advanceTimersByTimeAsync(450);
    expect(open).not.toHaveBeenCalled();
    const click = new MouseEvent('click', {
      bubbles: true,
      cancelable: true,
      detail: 1,
    });
    wrapper.element.dispatchEvent(click);
    expect(click.defaultPrevented).toBe(false);
  });

  it('opens after 450ms without a contextmenu event, then consumes the release click', async () => {
    pointer('pointerdown');
    await vi.advanceTimersByTimeAsync(449);
    expect(open).not.toHaveBeenCalled();
    await vi.advanceTimersByTimeAsync(1);
    expect(open).toHaveBeenCalledTimes(1);
    pointer('pointerup');
    const click = new MouseEvent('click', {
      bubbles: true,
      cancelable: true,
      detail: 1,
    });
    wrapper.element.dispatchEvent(click);
    expect(click.defaultPrevented).toBe(true);
    pointer('pointerdown');
    pointer('pointerup');
    const nextClick = new MouseEvent('click', {
      bubbles: true,
      cancelable: true,
      detail: 1,
    });
    wrapper.element.dispatchEvent(nextClick);
    expect(nextClick.defaultPrevented).toBe(false);
  });

  it('does not open twice when Android also emits contextmenu', async () => {
    pointer('pointerdown');
    await vi.advanceTimersByTimeAsync(450);
    const menu = pointer('contextmenu');
    expect(menu.defaultPrevented).toBe(true);
    expect(open).toHaveBeenCalledTimes(1);
  });

  it('consumes a release click over a newly opened menu without blocking a later deliberate action', async () => {
    const menuAction = document.createElement('button');
    const activate = vi.fn();
    menuAction.addEventListener('click', activate);
    document.body.appendChild(menuAction);
    try {
      pointer('pointerdown');
      await vi.advanceTimersByTimeAsync(450);
      pointer('pointerup');
      const releaseMouseDown = new MouseEvent('mousedown', {
        bubbles: true,
        cancelable: true,
        detail: 1,
      });
      menuAction.dispatchEvent(releaseMouseDown);
      expect(releaseMouseDown.defaultPrevented).toBe(true);
      menuAction.dispatchEvent(
        new MouseEvent('click', { bubbles: true, cancelable: true, detail: 1 })
      );
      expect(activate).not.toHaveBeenCalled();
      menuAction.dispatchEvent(
        new MouseEvent('pointerdown', { bubbles: true })
      );
      menuAction.dispatchEvent(
        new MouseEvent('click', { bubbles: true, cancelable: true, detail: 1 })
      );
      expect(activate).toHaveBeenCalledTimes(1);
    } finally {
      menuAction.remove();
    }
  });

  it('preserves keyboard activation after a long press', async () => {
    pointer('pointerdown');
    await vi.advanceTimersByTimeAsync(450);
    pointer('pointerup');
    const keyboardClick = new MouseEvent('click', {
      bubbles: true,
      cancelable: true,
      detail: 0,
    });
    wrapper.element.dispatchEvent(keyboardClick);
    expect(keyboardClick.defaultPrevented).toBe(false);
  });

  it('cancels movement that becomes a scroll', async () => {
    pointer('pointerdown');
    await vi.advanceTimersByTimeAsync(200);
    pointer('pointermove', 20, 35);
    await vi.advanceTimersByTimeAsync(300);
    expect(open).not.toHaveBeenCalled();
  });

  it('cancels pointer cancellation and selection mode', async () => {
    pointer('pointerdown');
    pointer('pointercancel');
    await vi.advanceTimersByTimeAsync(450);
    expect(open).not.toHaveBeenCalled();
    pointer('pointerdown');
    disabled = true;
    await vi.advanceTimersByTimeAsync(450);
    expect(open).not.toHaveBeenCalled();
  });

  it('keeps mouse gestures on the desktop path', async () => {
    pointer('pointerdown', 20, 20, 'mouse');
    await vi.advanceTimersByTimeAsync(450);
    expect(open).not.toHaveBeenCalled();
    expect(pointer('contextmenu', 20, 20, 'mouse').defaultPrevented).toBe(
      false
    );
  });
});
