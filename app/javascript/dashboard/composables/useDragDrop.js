import { onMounted, onUpdated, onBeforeUnmount } from 'vue';
import {
  Accessibility,
  DragDropManager,
  Droppable,
  Feedback,
  KeyboardSensor,
  PointerSensor,
  PointerActivationConstraints,
} from '@dnd-kit/dom';
import { Sortable } from '@dnd-kit/dom/sortable';

export const DRAG_DROP_DISTANCE = 5;
export const DRAG_DROP_TOUCH_DELAY = 220;
export const DRAG_DROP_ANIMATION = 260;
const TOUCH_TOLERANCE = 6;
const EASING = 'cubic-bezier(.2,.9,.3,1)';
const INTERACTIVE_TARGET =
  'button:not([data-drag-trigger]),a,input,select,textarea,u,[contenteditable=true],[data-no-drag]';

export const preventDragActivation = event =>
  Boolean(event.target.closest(INTERACTIVE_TARGET));

export function createDragDropController(options) {
  const sortables = new Map();
  const zones = new Map();
  const zoneContainers = new Map();
  const reducedMotion = () =>
    window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const duration = () =>
    reducedMotion() ? 0 : (options.animation ?? DRAG_DROP_ANIMATION);
  const easing = options.easing || EASING;
  let active = false;
  let destroyed = false;
  let snapshot = [];
  let settleFrame;
  let clickDocument;
  let activeElement;
  const suppressDragClick = event => {
    if (activeElement?.contains(event.target)) {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  };
  const releaseClick = () => {
    clickDocument?.removeEventListener('click', suppressDragClick, true);
    clickDocument = null;
    activeElement = null;
  };

  const manager = new DragDropManager({
    sensors: [
      PointerSensor.configure({
        activationConstraints: event =>
          event.pointerType === 'touch'
            ? [
                new PointerActivationConstraints.Delay({
                  value: DRAG_DROP_TOUCH_DELAY,
                  tolerance: TOUCH_TOLERANCE,
                }),
              ]
            : [
                new PointerActivationConstraints.Distance({
                  value: DRAG_DROP_DISTANCE,
                }),
              ],
        preventActivation: preventDragActivation,
      }),
      KeyboardSensor.configure({
        keyboardCodes: {
          start: ['Space'],
          end: ['Space', 'Enter', 'Tab'],
          cancel: ['Escape'],
          up: ['ArrowUp'],
          down: ['ArrowDown'],
          left: ['ArrowLeft'],
          right: ['ArrowRight'],
        },
        preventActivation: preventDragActivation,
      }),
    ],
    plugins: defaults =>
      defaults.map(plugin => {
        if (plugin === Feedback) {
          return Feedback.configure({
            feedback: 'clone',
            dropAnimation: reducedMotion()
              ? null
              : { duration: duration(), easing },
            keyboardTransition: reducedMotion()
              ? null
              : { duration: duration(), easing },
          });
        }
        if (plugin === Accessibility && options.accessibility) {
          return Accessibility.configure(options.accessibility);
        }
        return plugin;
      }),
  });

  const restore = () => {
    [...snapshot].reverse().forEach(item => {
      if (item.parent.isConnected && item.element.isConnected) {
        const next = item.next?.parentNode === item.parent ? item.next : null;
        item.parent.insertBefore(item.element, next);
      }
      const sortable = sortables.get(item.id);
      if (sortable) {
        sortable.group = item.group;
        sortable.index = item.index;
      }
    });
    snapshot = [];
  };

  const sync = () => {
    if (active || destroyed) return;
    const items = options.getItems();
    const dropZones = options.getZones?.() || [];
    const disabled = Boolean(options.disabled?.());
    const currentIds = new Set(items.map(item => item.id));
    sortables.forEach((sortable, id) => {
      if (!currentIds.has(id)) {
        sortable.destroy();
        sortables.delete(id);
      }
    });
    items.forEach(item => {
      let sortable = sortables.get(item.id);
      if (sortable && sortable.element !== item.element) {
        sortable.destroy();
        sortable = null;
      }
      if (!sortable) {
        const { activator, ...definition } = item;
        sortable = new Sortable({ ...definition, handle: activator }, manager);
        sortables.set(item.id, sortable);
      }
      sortable.group = item.group;
      sortable.index = item.index;
      sortable.data = item.data;
      sortable.disabled = disabled || item.disabled || false;
      sortable.transition = reducedMotion()
        ? null
        : { duration: duration(), easing };
    });
    const currentZones = new Set(dropZones.map(zone => zone.id));
    zones.forEach((zone, id) => {
      if (!currentZones.has(id)) {
        zone.destroy();
        zones.delete(id);
        zoneContainers.delete(id);
      }
    });
    dropZones.forEach(zone => {
      let instance = zones.get(zone.id);
      if (instance && instance.element !== zone.element) {
        instance.destroy();
        instance = null;
      }
      if (!instance) {
        const { container, ...definition } = zone;
        instance = new Droppable(definition, manager);
        zones.set(zone.id, instance);
      }
      zoneContainers.set(zone.id, zone.container || zone.element);
      instance.data = zone.data;
      instance.disabled = disabled || zone.disabled || false;
    });
  };

  const listeners = [
    manager.monitor.addEventListener('dragstart', event => {
      active = true;
      activeElement = event.operation.source.element;
      clickDocument = activeElement.ownerDocument;
      clickDocument.addEventListener('click', suppressDragClick, true);
      snapshot = [...sortables.values()].map(item => ({
        id: item.id,
        group: item.group,
        index: item.index,
        element: item.element,
        parent: item.element.parentNode,
        next: item.element.nextSibling,
      }));
      options.onDragStart?.(
        event.operation.source.data,
        manager.dragOperation.activatorEvent
      );
    }),
    manager.monitor.addEventListener('dragover', event => {
      const { source, target } = event.operation;
      if (!source || !target) return;
      const zone = zones.get(target.id);
      const targetGroup = zone ? zone.data.group : target.group;
      if (
        options.reorderWithinGroup === false &&
        source.group === targetGroup
      ) {
        event.preventDefault();
      }
      const atStart = options.dropPosition === 'start';
      if (
        typeof options.dropPosition === 'function' &&
        source.group !== targetGroup
      ) {
        event.preventDefault();
        const container = zone
          ? zoneContainers.get(zone.id)
          : target.element.parentNode;
        const pieces = [...container.children].filter(
          element => element !== source.element
        );
        const index = options.dropPosition({ source, group: targetGroup });
        container.insertBefore(source.element, pieces[index] || null);
        source.sortable.group = targetGroup;
        source.sortable.index = index;
        options.onDragOver?.({ group: targetGroup, data: target.data });
        return;
      }
      if (
        atStart &&
        !zone &&
        target.id !== source.id &&
        source.sortable.group !== target.group
      ) {
        // The gap always opens where the piece will land: first in the group.
        event.preventDefault();
        target.element.parentNode.prepend(source.element);
        source.sortable.group = target.group;
        source.sortable.index = 0;
      } else if (zone && source.sortable.group !== zone.data.group) {
        zoneContainers
          .get(zone.id)
          [atStart ? 'prepend' : 'append'](source.element);
        source.sortable.group = zone.data.group;
        source.sortable.index = atStart
          ? 0
          : [...sortables.values()].filter(
              item => item.id !== source.id && item.group === zone.data.group
            ).length;
      }
      options.onDragOver?.({
        group: zone ? zone.data.group : target.group,
        data: target.data,
      });
    }),
    manager.monitor.addEventListener('dragend', event => {
      const { source } = event.operation;
      const initial = snapshot.find(item => item.id === source?.id);
      const finish = () => {
        if (destroyed) return;
        const result = initial && {
          id: source.id,
          data: source.data,
          fromGroup: initial.group,
          toGroup: source.group,
          fromIndex: initial.index,
          toIndex: source.index,
          groups: [...sortables.values()]
            .sort((a, b) => a.index - b.index)
            .map(item => ({
              id: item.id,
              group: item.group,
              index: item.index,
            })),
        };
        restore();
        releaseClick();
        active = false;
        if (!event.canceled && event.operation.target && result)
          options.onDrop(result);
        options.onDragEnd?.({ canceled: event.canceled, result });
        queueMicrotask(sync);
      };
      const finishWhenIdle = () => {
        if (destroyed) return;
        if (manager.dragOperation.status.idle) finish();
        else settleFrame = requestAnimationFrame(finishWhenIdle);
      };
      queueMicrotask(finishWhenIdle);
    }),
  ];

  sync();
  return {
    refresh: sync,
    destroy() {
      destroyed = true;
      cancelAnimationFrame(settleFrame);
      releaseClick();
      listeners.forEach(remove => remove());
      sortables.forEach(item => item.destroy());
      zones.forEach(zone => zone.destroy());
      manager.destroy();
      restore();
    },
  };
}

export function useDragDrop(options) {
  let controller;
  onMounted(() => {
    controller = createDragDropController(options);
  });
  onUpdated(() => controller.refresh());
  onBeforeUnmount(() => controller.destroy());
  return { refresh: () => controller?.refresh() };
}
