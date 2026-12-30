import { createTooltip, destroyTooltip } from 'floating-vue';
import { nextTick, ref } from 'vue';
import { mount } from '@vue/test-utils';
import tooltip from '../conversationTooltip';
import { installNativeTitleTooltip } from '../nativeTitleTooltip';
import { CHAT_ACTION_TOOLTIP_CLASS } from '../chatActionTooltip';
import {
  FLOATING_PANEL_Z_INDEX,
  FLOATING_TOOLTIP_Z_INDEX,
} from 'dashboard/composables/useFloatingPanel';

vi.mock('floating-vue', () => ({
  createTooltip: vi.fn((element, options) => ({
    show: vi.fn(),
    options: ref(options),
  })),
  destroyTooltip: vi.fn(),
}));

describe('dashboard tooltip policy', () => {
  let dispose;
  let navigate;
  let removeRouteHook;

  const pointer = (element, type = 'pointerover', pointerType = 'mouse') => {
    const event = new MouseEvent(type, { bubbles: true });
    Object.defineProperty(event, 'pointerType', { value: pointerType });
    element.dispatchEvent(event);
  };

  const target = (markup = '<button title="Archive"><svg /></button>') => {
    const host = document.createElement('div');
    host.innerHTML = markup;
    document.body.appendChild(host);
    return host.firstElementChild;
  };

  beforeEach(() => {
    vi.useFakeTimers();
    removeRouteHook = vi.fn();
    dispose = installNativeTitleTooltip(document, {
      afterEach: callback => {
        navigate = callback;
        return removeRouteHook;
      },
    });
  });

  afterEach(() => {
    dispose();
    document.body.replaceChildren();
    vi.useRealTimers();
  });

  it('suppresses native and inherited titles immediately, then shows one black tooltip', () => {
    const button = target(
      '<div title="Parent"><button title="Archive"><svg /></button></div>'
    );
    pointer(button.querySelector('svg'));
    expect(document.querySelector('[title]')).toBeNull();
    vi.advanceTimersByTime(200);
    expect(createTooltip).toHaveBeenCalledTimes(1);
    expect(createTooltip).toHaveBeenCalledWith(
      button.firstElementChild,
      expect.objectContaining({
        content: 'Archive',
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        html: false,
        placement: 'bottom',
        flip: false,
        strategy: 'fixed',
      }),
      {}
    );
    pointer(button.querySelector('svg'), 'pointerout');
    expect(button.title).toBe('Parent');
    expect(button.firstElementChild.title).toBe('Archive');
  });

  it.each(['Archive', 'A completely different explanation'])(
    'does not show a tooltip on readable text even when title is %s',
    title => {
      const button = target(`<button title="${title}">Archive</button>`);
      pointer(button);
      vi.advanceTimersByTime(200);
      expect(createTooltip).not.toHaveBeenCalled();
      expect(button.hasAttribute('title')).toBe(false);
    }
  );

  it.each(['width', 'height'])('shows clipped text on the %s axis', axis => {
    const label = target('<span title="Long name">Long name</span>');
    const dimension = axis === 'width' ? 'Width' : 'Height';
    label.style.overflow = 'hidden';
    Object.defineProperties(label, {
      [`client${dimension}`]: { value: 30 },
      [`scroll${dimension}`]: { value: 100 },
    });
    pointer(label);
    vi.advanceTimersByTime(200);
    expect(createTooltip.mock.calls[0][1].content).toBe('Long name');
  });

  it('measures a clipped descendant instead of only the outer button', () => {
    const button = target(
      '<button title="Long name"><span>Long name</span></button>'
    );
    button.firstChild.style.overflowX = 'hidden';
    Object.defineProperties(button.firstChild, {
      clientWidth: { value: 30 },
      scrollWidth: { value: 100 },
    });
    pointer(button);
    vi.advanceTimersByTime(200);
    expect(createTooltip).toHaveBeenCalledTimes(1);
  });

  it('uses the directive content once, globally, without the conversation scope', async () => {
    const wrapper = mount(
      {
        directives: { tooltip },
        template:
          '<button v-tooltip="\'Directive\'" title="Native"><svg /></button>',
      },
      { attachTo: document.body }
    );
    pointer(wrapper.element);
    vi.advanceTimersByTime(200);
    await nextTick();
    expect(createTooltip).toHaveBeenCalledTimes(1);
    expect(createTooltip.mock.calls[0][1].content).toBe('Directive');
    wrapper.unmount();
  });

  it('shows a directive marked always even when its text is not clipped', async () => {
    const wrapper = mount(
      {
        directives: { tooltip },
        template:
          '<div><button id="a" v-tooltip="{ content: \'Citas, Atención\', always: true }">Citas +1</button><button id="b" v-tooltip="{ content: \'Citas\' }">Citas</button></div>',
      },
      { attachTo: document.body }
    );
    pointer(wrapper.find('#b').element);
    vi.advanceTimersByTime(200);
    expect(createTooltip).not.toHaveBeenCalled();
    pointer(wrapper.find('#a').element);
    vi.advanceTimersByTime(200);
    await nextTick();
    expect(createTooltip).toHaveBeenCalledTimes(1);
    expect(createTooltip.mock.calls[0][1].content).toBe('Citas, Atención');
    wrapper.unmount();
  });

  it('still shows on hover when focus came first and was dismissed', async () => {
    const wrapper = mount(
      {
        directives: { tooltip },
        template:
          '<button v-tooltip="{ content: \'Citas, Atención\', always: true }">Citas +1</button>',
      },
      { attachTo: document.body }
    );
    wrapper.element.dispatchEvent(new FocusEvent('focusin', { bubbles: true }));
    wrapper.element.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    vi.advanceTimersByTime(200);
    expect(createTooltip).not.toHaveBeenCalled();
    pointer(wrapper.element);
    vi.advanceTimersByTime(200);
    await nextTick();
    expect(createTooltip).toHaveBeenCalledTimes(1);
    wrapper.unmount();
  });

  it('preserves an icon accessible name while title is suppressed', () => {
    const button = target();
    pointer(button);
    expect(button.getAttribute('aria-label')).toBe('Archive');
    pointer(button, 'pointerout');
    expect(button.title).toBe('Archive');
    expect(button.hasAttribute('aria-label')).toBe(false);
  });

  it.each(['aria-label', 'aria-labelledby'])(
    'preserves an existing %s',
    attribute => {
      const button = target();
      button.setAttribute(attribute, 'existing');
      pointer(button);
      pointer(button, 'pointerout');
      expect(button.getAttribute(attribute)).toBe('existing');
    }
  );

  it('keeps Vue updates, suppresses the new native title and updates the accessible name', async () => {
    const button = target();
    pointer(button);
    button.title = 'New name';
    await Promise.resolve();
    expect(button.hasAttribute('title')).toBe(false);
    expect(button.getAttribute('aria-label')).toBe('New name');
    pointer(button, 'pointerout');
    expect(button.title).toBe('New name');
  });

  it('keeps a title updated in the same task as navigation', () => {
    const button = target();
    pointer(button);
    button.title = 'New name';
    navigate();
    expect(button.title).toBe('New name');
  });

  it.each([
    '<button title="Details"><span class="sr-only">Contact name</span><svg /></button>',
    '<button title="Details"><img alt="Contact name" /></button>',
    '<img title="Details" alt="Contact name" />',
  ])('preserves names supplied by hidden text or image alt: %s', markup => {
    const button = target(markup);
    pointer(button);
    expect(button.hasAttribute('aria-label')).toBe(false);
  });

  it.each(['pointerdown', 'click', 'scroll', 'Escape', 'route'])(
    'dismisses on %s without restoring a native tooltip under the mouse',
    action => {
      const button = target();
      pointer(button);
      vi.advanceTimersByTime(200);
      if (action === 'route') navigate();
      else if (action === 'Escape')
        document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
      else button.dispatchEvent(new Event(action, { bubbles: true }));
      expect(destroyTooltip).toHaveBeenCalledWith(button);
      if (action !== 'route') expect(button.hasAttribute('title')).toBe(false);
    }
  );

  it('cancels a pending tooltip on click', () => {
    const button = target();
    pointer(button);
    button.click();
    vi.advanceTimersByTime(200);
    expect(createTooltip).not.toHaveBeenCalled();
  });

  it('disposes when the target disappears', async () => {
    const button = target();
    pointer(button);
    vi.advanceTimersByTime(200);
    button.remove();
    await Promise.resolve();
    expect(destroyTooltip).toHaveBeenCalledWith(button);
    expect(button.title).toBe('Archive');
  });

  it.each(['hidden', 'display', 'visibility'])(
    'closes when an ancestor becomes invisible through %s',
    async mode => {
      const parent = target(
        '<div><button title="Archive"><svg /></button></div>'
      );
      pointer(parent.firstChild);
      vi.advanceTimersByTime(200);
      if (mode === 'hidden') parent.hidden = true;
      if (mode === 'display') parent.style.display = 'none';
      if (mode === 'visibility') parent.style.visibility = 'hidden';
      await Promise.resolve();
      expect(destroyTooltip).toHaveBeenCalledWith(parent.firstChild);
    }
  );

  it('shows only the latest target during rapid pointer movement', () => {
    const first = target();
    const second = target();
    pointer(first);
    pointer(second);
    vi.advanceTimersByTime(200);
    expect(createTooltip).toHaveBeenCalledTimes(1);
    expect(createTooltip.mock.calls[0][0]).toBe(second);
  });

  it('never opens on touch or the focus generated by touch', () => {
    const button = target();
    pointer(button, 'pointerover', 'touch');
    button.dispatchEvent(new FocusEvent('focusin', { bubbles: true }));
    vi.advanceTimersByTime(200);
    expect(createTooltip).not.toHaveBeenCalled();
    pointer(button);
    vi.advanceTimersByTime(200);
    expect(createTooltip).toHaveBeenCalledTimes(1);
  });

  it('also supports keyboard focus', () => {
    const button = target();
    button.dispatchEvent(new FocusEvent('focusin', { bubbles: true }));
    vi.advanceTimersByTime(200);
    expect(createTooltip).toHaveBeenCalledTimes(1);
  });

  it('treats title HTML as literal text', () => {
    const button = target();
    button.title = '<img src=x onerror=alert(1)>';
    pointer(button);
    vi.advanceTimersByTime(200);
    expect(createTooltip.mock.calls[0][1]).toMatchObject({
      content: '<img src=x onerror=alert(1)>',
      html: false,
    });
  });

  it.each([
    '<iframe title="Email"></iframe>',
    '<div class="prose"><a title="Customer link">link</a></div>',
  ])(
    'does not convert frames or customer content into UI tooltips: %s',
    markup => {
      const element = target(markup);
      const node = element.querySelector('[title]') || element;
      pointer(node);
      vi.advanceTimersByTime(200);
      expect(createTooltip).not.toHaveBeenCalled();
      pointer(node, 'pointerout');
      expect(node.title).toBeTruthy();
    }
  );

  it('keeps a dialog tooltip in the top layer and inherits RTL', () => {
    const dialog = target(
      '<dialog open dir="rtl"><button title="Archive"><svg /></button></dialog>'
    );
    pointer(dialog.firstChild);
    vi.advanceTimersByTime(200);
    expect(createTooltip.mock.calls[0][1].container).toBe(dialog);
    expect(dialog.dir).toBe('rtl');
  });

  it('keeps a floating panel tooltip in its top layer above the panel', () => {
    const panel = target(
      '<div data-floating-panel popover="manual"><button title="Help"><svg /></button></div>'
    );
    pointer(panel.querySelector('button'));
    vi.advanceTimersByTime(200);
    expect(createTooltip.mock.calls[0][1]).toMatchObject({
      container: panel,
      zIndex: FLOATING_TOOLTIP_Z_INDEX,
    });
    expect(FLOATING_TOOLTIP_Z_INDEX).toBeGreaterThan(FLOATING_PANEL_Z_INDEX);
  });

  it('leaves locally managed tooltips in control', () => {
    const button = target();
    button.classList.add('v-popper--has-tooltip');
    pointer(button);
    vi.advanceTimersByTime(200);
    expect(createTooltip).not.toHaveBeenCalled();
    expect(button.hasAttribute('title')).toBe(false);
  });

  it('cleans up timers, listeners, observer and route hook', async () => {
    const button = target();
    pointer(button);
    dispose();
    vi.advanceTimersByTime(200);
    button.title = 'Updated after dispose';
    await Promise.resolve();
    pointer(button);
    expect(button.title).toBe('Updated after dispose');
    expect(createTooltip).not.toHaveBeenCalled();
    expect(removeRouteHook).toHaveBeenCalled();
  });
});
