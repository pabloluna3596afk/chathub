import { beforeEach, afterEach, describe, expect, it, vi } from 'vitest';
import {
  createDragDropController,
  preventDragActivation,
} from '../useDragDrop';

const state = vi.hoisted(() => ({ managers: [], items: [], zones: [] }));
vi.mock('@dnd-kit/dom', () => {
  const configurable = () => ({ configure: options => ({ options }) });
  const Feedback = configurable();
  const Accessibility = configurable();
  return {
    Feedback,
    Accessibility,
    PointerSensor: configurable(),
    KeyboardSensor: configurable(),
    PointerActivationConstraints: {
      Delay: function Delay(options) {
        Object.assign(this, options);
      },
      Distance: function Distance(options) {
        Object.assign(this, options);
      },
    },
    DragDropManager: function DragDropManager(options) {
      this.options = options;
      this.dragOperation = { status: { idle: true } };
      this.listeners = new Map();
      this.monitor = {
        addEventListener: (name, callback) => {
          this.listeners.set(name, callback);
          return () => this.listeners.delete(name);
        },
      };
      this.destroy = vi.fn();
      state.managers.push(this);
    },
    Droppable: function Droppable(options) {
      Object.assign(this, options);
      this.destroy = vi.fn();
      state.zones.push(this);
    },
  };
});
vi.mock('@dnd-kit/dom/sortable', () => ({
  Sortable: function Sortable(options) {
    Object.assign(this, options);
    this.destroy = vi.fn();
    this.sortable = this;
    state.items.push(this);
  },
}));

beforeEach(() => {
  vi.useFakeTimers();
  vi.stubGlobal(
    'matchMedia',
    vi.fn(() => ({ matches: false }))
  );
  state.managers.length = 0;
  state.items.length = 0;
  state.zones.length = 0;
  document.body.innerHTML =
    '<ul><li>A<button>Menu</button><a href="#">Link</a></li><li>B</li></ul>';
});
afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
  document.body.innerHTML = '';
});

describe('shared drag and drop adapter', () => {
  it('allows the whole piece and the main click target while preserving nested controls', () => {
    const item = document.querySelector('li');
    expect(preventDragActivation({ target: item })).toBe(false);
    expect(
      preventDragActivation({ target: item.querySelector('button') })
    ).toBe(true);
    expect(preventDragActivation({ target: item.querySelector('a') })).toBe(
      true
    );
    item.querySelector('button').setAttribute('data-drag-trigger', '');
    expect(
      preventDragActivation({ target: item.querySelector('button') })
    ).toBe(false);
  });

  it('restores framework-owned DOM before reporting the reordered model', async () => {
    const list = document.querySelector('ul');
    const elements = [...list.children];
    const onDrop = vi.fn(() => expect([...list.children]).toEqual(elements));
    const controller = createDragDropController({
      getItems: () =>
        elements.map((element, index) => ({
          id: element.textContent,
          element,
          index,
          group: 'list',
          data: {},
        })),
      onDrop,
    });
    const manager = state.managers[0];
    const source = state.items[0];
    manager.listeners.get('dragstart')({ operation: { source } });
    list.append(elements[0]);
    source.index = 1;
    state.items[1].index = 0;
    manager.listeners.get('dragend')({
      canceled: false,
      operation: { source, target: source },
    });
    expect(onDrop).not.toHaveBeenCalled();
    await vi.runAllTimersAsync();
    expect(onDrop).toHaveBeenCalledWith(
      expect.objectContaining({
        fromIndex: 0,
        toIndex: 1,
        fromGroup: 'list',
        toGroup: 'list',
      })
    );
    controller.destroy();
  });

  it('supports dropping into an empty group and reports its destination', async () => {
    const item = document.querySelector('li');
    const empty = document.createElement('ul');
    document.body.append(empty);
    const onDrop = vi.fn();
    const controller = createDragDropController({
      getItems: () => [
        { id: 'a', element: item, group: 'first', index: 0, data: {} },
      ],
      getZones: () => [
        { id: 'empty', element: empty, data: { group: 'second' } },
      ],
      onDrop,
    });
    const manager = state.managers[0];
    const source = state.items[0];
    manager.listeners.get('dragstart')({ operation: { source } });
    manager.listeners.get('dragover')({
      operation: { source, target: state.zones[0] },
    });
    expect(item.parentElement).toBe(empty);
    manager.listeners.get('dragend')({
      canceled: false,
      operation: { source, target: state.zones[0] },
    });
    await vi.runAllTimersAsync();
    expect(onDrop).toHaveBeenCalledWith(
      expect.objectContaining({
        fromGroup: 'first',
        toGroup: 'second',
        toIndex: 0,
      })
    );
    controller.destroy();
  });

  it('waits for the library to finish dropping before restoring DOM and notifying Vue', async () => {
    const element = document.querySelector('li');
    const onDrop = vi.fn();
    const controller = createDragDropController({
      getItems: () => [{ id: 'a', element, group: 'list', index: 0, data: {} }],
      onDrop,
    });
    const manager = state.managers[0];
    manager.dragOperation.status.idle = false;
    manager.listeners.get('dragstart')({
      operation: { source: state.items[0] },
    });
    manager.listeners.get('dragend')({
      canceled: false,
      operation: { source: state.items[0], target: state.items[0] },
    });
    await vi.advanceTimersByTimeAsync(500);
    expect(onDrop).not.toHaveBeenCalled();
    manager.dragOperation.status.idle = true;
    await vi.advanceTimersByTimeAsync(32);
    expect(onDrop).toHaveBeenCalledOnce();
    controller.destroy();
  });

  it('does not commit a canceled operation and removes listeners, instances and delayed work on destroy', async () => {
    const element = document.querySelector('li');
    const onDrop = vi.fn();
    const controller = createDragDropController({
      getItems: () => [{ id: 'a', element, group: 'list', index: 0, data: {} }],
      onDrop,
    });
    const manager = state.managers[0];
    manager.listeners.get('dragstart')({
      operation: { source: state.items[0] },
    });
    manager.listeners.get('dragend')({
      canceled: true,
      operation: { source: state.items[0], target: state.items[0] },
    });
    controller.destroy();
    await vi.runAllTimersAsync();
    expect(onDrop).not.toHaveBeenCalled();
    expect(manager.listeners.size).toBe(0);
    expect(manager.destroy).toHaveBeenCalledOnce();
    expect(state.items[0].destroy).toHaveBeenCalledOnce();
  });

  it('honors reduced motion and replaces removed DOM registrations', () => {
    vi.spyOn(window, 'matchMedia').mockReturnValue({ matches: true });
    let items = [
      {
        id: 'a',
        element: document.querySelector('li'),
        group: 'list',
        index: 0,
        data: {},
      },
    ];
    const controller = createDragDropController({
      getItems: () => items,
      onDrop: vi.fn(),
    });
    expect(state.items[0].transition).toBeNull();
    items = [];
    controller.refresh();
    expect(state.items[0].destroy).toHaveBeenCalledOnce();
    controller.destroy();
  });
});
