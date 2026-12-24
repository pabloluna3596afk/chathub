import { onBeforeUnmount } from 'vue';
import { useEventListener } from '@vueuse/core';

export function useConversationLongPress(open, disabled) {
  let timer;
  let origin;
  let holding = false;
  let suppressClick = false;
  let lastTouch = 0;

  const cancel = () => {
    clearTimeout(timer);
    origin = null;
  };
  const onPointerDown = event => {
    if (
      event.pointerType === 'mouse' ||
      event.isPrimary === false ||
      disabled()
    )
      return;
    lastTouch = Date.now();
    origin = {
      x: event.clientX,
      y: event.clientY,
      target: event.currentTarget,
    };
    timer = setTimeout(() => {
      if (disabled() || !origin) return;
      holding = true;
      suppressClick = true;
      open(origin);
      navigator.vibrate?.(12);
    }, 450);
  };
  const onPointerMove = event => {
    if (!origin || holding) return;
    if (Math.hypot(event.clientX - origin.x, event.clientY - origin.y) > 9)
      cancel();
  };
  const onContextMenu = event => {
    if (event.pointerType === 'touch' || Date.now() - lastTouch < 1000) {
      event.preventDefault();
      event.stopPropagation();
    }
  };
  useEventListener(
    window,
    'pointerdown',
    () => {
      if (!holding) suppressClick = false;
    },
    { capture: true }
  );
  useEventListener(
    window,
    'pointerup',
    () => {
      holding = false;
      cancel();
    },
    { capture: true }
  );
  useEventListener(
    window,
    'pointercancel',
    () => {
      holding = false;
      cancel();
    },
    { capture: true }
  );
  useEventListener(
    window,
    ['mousedown', 'click'],
    event => {
      if (!suppressClick || event.detail === 0) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      if (event.type === 'click') suppressClick = false;
    },
    { capture: true }
  );
  useEventListener(
    window,
    'scroll',
    () => {
      if (!holding) cancel();
    },
    { capture: true, passive: true }
  );
  onBeforeUnmount(cancel);

  return { onPointerDown, onPointerMove, cancel, onContextMenu };
}
