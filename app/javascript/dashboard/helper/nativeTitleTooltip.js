import { createTooltip, destroyTooltip } from 'floating-vue';
import { useResizeObserver } from '@vueuse/core';
import { CHAT_ACTION_TOOLTIP_CLASS } from './chatActionTooltip';
import { FLOATING_TOOLTIP_Z_INDEX } from 'dashboard/composables/useFloatingPanel';

const SHOW_DELAY = 200;
const directiveOptions = new WeakMap();
const refreshCallbacks = new WeakMap();
const EXCLUDED = 'iframe, .prose, .ProseMirror, [contenteditable="true"]';

const visibleText = element => {
  if (element.matches('input, textarea')) return element.value.trim();
  const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT);
  let text = '';
  while (walker.nextNode()) {
    const parent = walker.currentNode.parentElement;
    const style = getComputedStyle(parent);
    if (
      !parent.closest('svg, [aria-hidden="true"], .sr-only') &&
      style.display !== 'none' &&
      style.visibility !== 'hidden'
    ) {
      text += walker.currentNode.textContent;
    }
  }
  return text.trim();
};

export const isTitleUseful = element => {
  if (!visibleText(element)) return true;
  return [element, ...element.querySelectorAll('*')].some(node => {
    const style = getComputedStyle(node);
    return (
      (node.clientWidth > 0 &&
        node.scrollWidth > node.clientWidth + 1 &&
        ['hidden', 'clip'].includes(style.overflowX || style.overflow)) ||
      (node.clientHeight > 0 &&
        node.scrollHeight > node.clientHeight + 1 &&
        ['hidden', 'clip'].includes(style.overflowY || style.overflow))
    );
  });
};

export const dashboardTooltip = {
  beforeMount(element, binding) {
    directiveOptions.set(element, binding.value);
  },
  updated(element, binding) {
    directiveOptions.set(element, binding.value);
    refreshCallbacks.get(element)?.();
  },
  beforeUnmount(element) {
    directiveOptions.delete(element);
  },
};

export const installNativeTitleTooltip = (root = document, router = null) => {
  let active;
  let timer;
  let titles = [];
  let observer;
  let stopObservingResize;
  let lastPointerType;

  const dismiss = () => {
    clearTimeout(timer);
    if (active?.shown) destroyTooltip(active.element);
    if (active) {
      active.shown = false;
      active.dismissed = true;
    }
  };

  const release = () => {
    dismiss();
    if (active?.element) refreshCallbacks.delete(active.element);
    observer?.disconnect();
    stopObservingResize?.();
    titles.forEach(({ element, title, label }) => {
      // Vue can update the attribute in the same task as a route change.
      if (!element.hasAttribute('title')) element.setAttribute('title', title);
      if (label !== null && element.getAttribute('aria-label') === label) {
        element.removeAttribute('aria-label');
      }
    });
    titles = [];
    active = undefined;
  };

  const suppressTitle = element => {
    const title = element.getAttribute('title');
    if (title === null) return;
    let entry = titles.find(item => item.element === element);
    if (!entry) {
      entry = { element, title, label: null };
      titles.push(entry);
    }
    entry.title = title;
    if (
      !element.hasAttribute('aria-labelledby') &&
      (!element.hasAttribute('aria-label') ||
        element.getAttribute('aria-label') === entry.label) &&
      !element.textContent.trim() &&
      !element.matches('[alt]') &&
      !element.querySelector('img[alt], [aria-label], [aria-labelledby]')
    ) {
      element.setAttribute('aria-label', title);
      entry.label = title;
    }
    element.removeAttribute('title');
    if (active?.element === element) refreshCallbacks.get(element)?.();
  };

  const getOptions = element => {
    if (!directiveOptions.has(element)) {
      return { content: titles.find(item => item.element === element)?.title };
    }
    const value = directiveOptions.get(element);
    return typeof value === 'string' ? { content: value } : value;
  };

  const show = () => {
    if (
      !active ||
      active.dismissed ||
      !active.element.isConnected ||
      active.target.closest('.v-popper--has-tooltip')
    ) {
      return;
    }
    const { element } = active;
    const options = getOptions(element);
    const content = options?.content;
    if (!content || options?.disabled) return;
    // `always` is for content that adds what the element does not show ("Citas +1").
    if (!options?.always && !isTitleUseful(element)) return;
    active.shown = true;
    const tooltip = createTooltip(
      element,
      {
        content,
        html: false,
        triggers: [],
        delay: 0,
        strategy: 'fixed',
        zIndex: FLOATING_TOOLTIP_Z_INDEX,
        placement: options?.placement === 'right' ? 'right' : 'bottom',
        flip: false,
        shift: true,
        disposeTimeout: 0,
        container:
          element.closest(
            'dialog[open], [data-floating-panel][popover=manual]'
          ) ||
          document.querySelector('#app[dir]') ||
          document.body,
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        onApplyShow: () => {
          const popper = document.getElementById(
            element.getAttribute('aria-describedby')
          );
          if (
            popper &&
            options?.placement === 'right' &&
            popper.getBoundingClientRect().width + 12 >
              window.innerWidth - element.getBoundingClientRect().right
          ) {
            tooltip.options.value.placement = 'bottom';
          }
        },
      },
      {}
    );
    active.tooltip = tooltip;
    tooltip.show();
  };

  const remeasure = () => {
    if (!active?.element || active.dismissed) return;
    if (active.shown) {
      const options = getOptions(active.element);
      if (
        !options?.content ||
        options.disabled ||
        (!options.always && !isTitleUseful(active.element))
      ) {
        destroyTooltip(active.element);
        active.shown = false;
      } else {
        active.tooltip.options.value.content = options.content;
      }
    } else if (!active.shown) {
      clearTimeout(timer);
      timer = setTimeout(show, SHOW_DELAY);
    }
  };

  const enter = event => {
    if (!(event.target instanceof Element)) return;
    if (event.type === 'pointerover') lastPointerType = event.pointerType;
    if (event.pointerType === 'touch' || lastPointerType === 'touch') {
      release();
      return;
    }
    if (active?.target === event.target) {
      // Focus can arrive first (a menu gives it back on close); the pointer that
      // comes later still deserves its tooltip.
      if (event.type === 'pointerover' && !active.hovered && !active.shown) {
        active.hovered = true;
        active.dismissed = false;
        clearTimeout(timer);
        if (active.element) timer = setTimeout(show, SHOW_DELAY);
      }
      return;
    }
    release();
    let candidate;
    for (
      let element = event.target;
      element && element !== root;
      element = element.parentElement
    ) {
      // Suppress inherited titles too; message contents never reach Floating Vue.
      if (!candidate && !element.closest(EXCLUDED)) {
        if (
          directiveOptions.has(element) ||
          element.getAttribute('title')?.trim()
        ) {
          candidate = element;
        }
      }
      suppressTitle(element);
    }
    if (!candidate && !titles.length) return;
    active = {
      element: candidate,
      target: event.target,
      shown: false,
      hovered: event.type === 'pointerover',
    };
    if (candidate) refreshCallbacks.set(candidate, remeasure);
    observer = new MutationObserver(() => {
      if (!event.target.isConnected) {
        release();
        return;
      }
      for (
        let element = event.target;
        element && element !== root;
        element = element.parentElement
      ) {
        const style = getComputedStyle(element);
        if (
          element.hidden ||
          style.display === 'none' ||
          style.visibility === 'hidden'
        ) {
          release();
          return;
        }
        suppressTitle(element);
      }
      remeasure();
    });
    observer.observe(root, {
      childList: true,
      subtree: true,
    });
    for (
      let element = event.target;
      element && element !== root;
      element = element.parentElement
    ) {
      observer.observe(element, {
        attributes: true,
        attributeFilter: ['title', 'class', 'style', 'hidden', 'open'],
      });
    }
    // Locally managed tooltips, such as the sidebar, own their hover.
    if (candidate && !event.target.closest('.v-popper--has-tooltip')) {
      timer = setTimeout(show, SHOW_DELAY);
      const { stop } = useResizeObserver(candidate, remeasure);
      stopObservingResize = stop;
    }
  };

  const leave = event => {
    if (!active?.target.contains(event.relatedTarget)) release();
  };
  const keydown = event => {
    if (event.key === 'Tab') lastPointerType = 'keyboard';
    if (event.key === 'Escape') dismiss();
  };
  const listeners = [
    ['pointerover', enter],
    ['pointerout', leave],
    ['focusin', enter],
    ['focusout', leave],
    ['pointerdown', dismiss],
    ['click', dismiss],
    ['scroll', dismiss],
    ['keydown', keydown],
  ];
  listeners.forEach(([name, handler]) =>
    root.addEventListener(name, handler, true)
  );
  window.addEventListener('blur', release);
  window.addEventListener('resize', remeasure);
  const removeRouteHook = router?.afterEach(release);
  return () => {
    release();
    removeRouteHook?.();
    window.removeEventListener('blur', release);
    window.removeEventListener('resize', remeasure);
    listeners.forEach(([name, handler]) =>
      root.removeEventListener(name, handler, true)
    );
  };
};
