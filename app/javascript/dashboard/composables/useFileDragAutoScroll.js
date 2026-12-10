import { onBeforeUnmount } from 'vue';
import { useEventListener } from '@vueuse/core';
import {
  FILE_DRAG_EDGE_SIZE,
  FILE_DRAG_MAX_SCROLL_SPEED,
  isFileDrag,
} from './useConversationFileDrop';

export const useFileDragAutoScroll = listRef => {
  let animationFrame;
  let previousTime = null;
  let pointerY;

  const stopFileDragScroll = () => {
    cancelAnimationFrame(animationFrame);
    animationFrame = null;
    previousTime = null;
  };

  const scroll = time => {
    const list = listRef.value;
    const { top, bottom, height } = list.getBoundingClientRect();
    const edge = Math.min(FILE_DRAG_EDGE_SIZE, height / 2);
    const distance =
      pointerY < top + edge
        ? -Math.min(1, (top + edge - pointerY) / edge)
        : Math.max(0, Math.min(1, (pointerY - bottom + edge) / edge));
    const elapsed =
      previousTime === null ? 0 : Math.min(time - previousTime, 50);
    list.scrollTop += (distance * FILE_DRAG_MAX_SCROLL_SPEED * elapsed) / 1000;
    previousTime = time;
    animationFrame = requestAnimationFrame(scroll);
  };

  const onFileDragOver = event => {
    if (!isFileDrag(event)) return;
    event.preventDefault();
    pointerY = event.clientY;
    if (!animationFrame) animationFrame = requestAnimationFrame(scroll);
  };

  const onFileDragLeave = event => {
    if (event.currentTarget.contains(event.relatedTarget)) return;
    stopFileDragScroll();
  };

  onBeforeUnmount(stopFileDragScroll);
  useEventListener(document, 'drop', stopFileDragScroll, { capture: true });
  useEventListener(document, 'dragend', stopFileDragScroll);

  return { onFileDragOver, onFileDragLeave, stopFileDragScroll };
};
