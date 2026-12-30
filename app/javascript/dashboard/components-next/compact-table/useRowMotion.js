import {
  onBeforeUpdate,
  onBeforeUnmount,
  onMounted,
  onUpdated,
  unref,
} from 'vue';
import { usePreferredReducedMotion } from '@vueuse/core';

const MOVE_DURATION = 200;
const MOVE_EASING = 'cubic-bezier(0.4, 0, 0.2, 1)';

export function useRowMotion(container, rowKeys, enabled) {
  const reducedMotion = usePreferredReducedMotion();
  let previousKeys = [];
  let positions = new Map();
  let animations = [];

  const cancel = () => {
    animations.forEach(animation => animation.cancel());
    animations = [];
  };
  const measure = () => {
    const root = unref(container);
    if (!root) return new Map();
    const bounds = root.getBoundingClientRect();
    const top = Math.max(0, bounds.top);
    const bottom = Math.min(window.innerHeight, bounds.bottom);
    return new Map(
      [...root.querySelectorAll('[data-row-key]')].map(element => {
        const targets =
          element.tagName === 'TR' ? [...element.cells] : [element];
        const rect = targets[0].getBoundingClientRect();
        return [
          element.dataset.rowKey,
          {
            targets,
            top: rect.top,
            left: rect.left,
            visible: rect.bottom > top && rect.top < bottom,
          },
        ];
      })
    );
  };

  onMounted(() => {
    previousKeys = [...unref(rowKeys)];
  });
  onBeforeUpdate(() => {
    const keys = unref(rowKeys);
    const reordered =
      previousKeys.length &&
      keys.some((key, index) => key !== previousKeys[index]);
    positions =
      unref(enabled) && reducedMotion.value !== 'reduce' && reordered
        ? measure()
        : new Map();
    cancel();
  });
  onUpdated(() => {
    previousKeys = [...unref(rowKeys)];
    if (!positions.size) return;
    const nextPositions = measure();
    // Finish all geometry reads before starting any animation.
    nextPositions.forEach((next, key) => {
      const previous = positions.get(key);
      if (!previous || (!previous.visible && !next.visible)) return;
      const x = previous.left - next.left;
      const y = previous.top - next.top;
      if (!x && !y) return;
      next.targets.forEach(element => {
        animations.push(
          element.animate(
            [
              { transform: `translate(${x}px, ${y}px)` },
              { transform: 'translate(0, 0)' },
            ],
            { duration: MOVE_DURATION, easing: MOVE_EASING }
          )
        );
      });
    });
    positions = new Map();
  });
  onBeforeUnmount(cancel);
}
