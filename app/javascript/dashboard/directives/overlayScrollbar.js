import { h, render } from 'vue';
import OverlayScrollbar from '../components-next/scrollbar/OverlayScrollbar.vue';

const surfaces = new WeakMap();
const HIDDEN_SCROLLBAR = [
  '![scrollbar-width:none]',
  '[&::-webkit-scrollbar]:!hidden',
];

const removeRail = (element, state) => {
  if (!state.host) return;
  render(null, state.host);
  state.host.remove();
  element.classList.remove(...state.classes);
  element.removeAttribute('data-overlay-scroll-content');
  if (state.tabIndexAdded) element.removeAttribute('tabindex');
  state.host = null;
};

const refresh = element => {
  const state = surfaces.get(element);
  const style = getComputedStyle(element);
  if (!/auto|scroll/.test(style.overflowY)) {
    removeRail(element, state);
    return;
  }
  if (!state.host) {
    state.host = document.createElement('div');
    state.host.className = 'contents';
    state.host.setAttribute('aria-hidden', 'true');
    state.classes = HIDDEN_SCROLLBAR.filter(
      name => !element.classList.contains(name)
    );
    if (style.position === 'static') state.classes.push('relative');
    if (parseFloat(style.paddingInlineEnd) < 12) state.classes.push('!pe-3');
    element.classList.add(...state.classes);
    element.setAttribute('data-overlay-scroll-content', '');
    state.tabIndexAdded = !element.hasAttribute('tabindex');
    if (state.tabIndexAdded) element.setAttribute('tabindex', '0');
    element.append(state.host);
    render(h(OverlayScrollbar, { target: element }), state.host);
  } else {
    element.classList.add(...state.classes);
    if (state.host.parentElement !== element) element.append(state.host);
  }
};

export default {
  mounted(element) {
    const observer = new ResizeObserver(() => refresh(element));
    surfaces.set(element, { observer, host: null, classes: [] });
    observer.observe(element);
    refresh(element);
  },
  updated: refresh,
  beforeUnmount(element) {
    const state = surfaces.get(element);
    state.observer.disconnect();
    removeRail(element, state);
    surfaces.delete(element);
  },
};
