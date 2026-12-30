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

  const setupTwoGroups = () => {
    document.body.innerHTML =
      '<ul id="a"><li>A1</li><li>A2</li></ul><ul id="b"><li>B1</li><li>B2</li></ul>';
    const [a, b] = document.querySelectorAll('ul');
    const lists = { a, b };
    return { lists, items: [...a.children, ...b.children] };
  };
  const defineItems = (items, lists) =>
    items.map((element, i) => ({
      id: element.textContent,
      element,
      group: element.parentElement === lists.a ? 'a' : 'b',
      index: i % 2,
      data: {},
    }));

  it('opens the gap first in the destination whatever item the pointer is over', async () => {
    const { lists, items } = setupTwoGroups();
    const onDrop = vi.fn();
    const controller = createDragDropController({
      dropPosition: 'start',
      reorderWithinGroup: false,
      getItems: () => defineItems(items, lists),
      onDrop,
    });
    const manager = state.managers[0];
    const source = state.items[0];
    const lower = state.items[3];
    manager.listeners.get('dragstart')({ operation: { source } });
    const event = {
      operation: { source, target: lower },
      preventDefault: vi.fn(),
    };
    manager.listeners.get('dragover')(event);
    expect(event.preventDefault).toHaveBeenCalled();
    expect([...lists.b.children].map(item => item.textContent)).toEqual([
      'A1',
      'B1',
      'B2',
    ]);
    const second = { ...event, preventDefault: vi.fn() };
    second.operation = { source, target: state.items[2] };
    manager.listeners.get('dragover')(second);
    expect(second.preventDefault).toHaveBeenCalled();
    expect(lists.b.firstElementChild.textContent).toBe('A1');
    manager.listeners.get('dragend')({
      canceled: false,
      operation: { source, target: lower },
    });
    await vi.runAllTimersAsync();
    expect(onDrop).toHaveBeenCalledWith(
      expect.objectContaining({ fromGroup: 'a', toGroup: 'b', toIndex: 0 })
    );
    // Final DOM is the original one: nothing moves a second time.
    expect([...lists.a.children].map(item => item.textContent)).toEqual([
      'A1',
      'A2',
    ]);
    controller.destroy();
  });

  it.each([0, 1, 2])(
    'uses a computed drop position %s instead of pointer height',
    index => {
      const { lists, items } = setupTwoGroups();
      const dropPosition = vi.fn(() => index);
      const controller = createDragDropController({
        dropPosition,
        reorderWithinGroup: false,
        getItems: () => defineItems(items, lists),
        onDrop: vi.fn(),
      });
      const manager = state.managers[0];
      const source = state.items[0];
      manager.listeners.get('dragstart')({ operation: { source } });
      const preventDefault = vi.fn();
      manager.listeners.get('dragover')({
        operation: { source, target: state.items[3] },
        preventDefault,
      });
      expect(dropPosition).toHaveBeenCalledWith({ source, group: 'b' });
      expect(preventDefault).toHaveBeenCalled();
      expect([...lists.b.children].indexOf(source.element)).toBe(index);
      expect(source.sortable.index).toBe(index);
      controller.destroy();
    }
  );

  it('puts the gap first in an empty destination zone too', () => {
    const { lists, items } = setupTwoGroups();
    const empty = document.createElement('ul');
    document.body.append(empty);
    const controller = createDragDropController({
      dropPosition: 'start',
      getItems: () => defineItems(items, lists),
      getZones: () => [{ id: 'z', element: empty, data: { group: 'c' } }],
      onDrop: vi.fn(),
    });
    const manager = state.managers[0];
    const source = state.items[0];
    manager.listeners.get('dragstart')({ operation: { source } });
    manager.listeners.get('dragover')({
      operation: { source, target: state.zones[0] },
      preventDefault: vi.fn(),
    });
    expect(empty.firstElementChild.textContent).toBe('A1');
    controller.destroy();
  });

  it('restores the original DOM when a drag is canceled', async () => {
    const { lists, items } = setupTwoGroups();
    const onDrop = vi.fn();
    const controller = createDragDropController({
      dropPosition: 'start',
      getItems: () => defineItems(items, lists),
      onDrop,
    });
    const manager = state.managers[0];
    const source = state.items[0];
    manager.listeners.get('dragstart')({ operation: { source } });
    manager.listeners.get('dragover')({
      operation: { source, target: state.items[3] },
      preventDefault: vi.fn(),
    });
    manager.listeners.get('dragend')({
      canceled: true,
      operation: { source, target: state.items[3] },
    });
    await vi.runAllTimersAsync();
    expect(onDrop).not.toHaveBeenCalled();
    expect([...lists.a.children].map(item => item.textContent)).toEqual([
      'A1',
      'A2',
    ]);
    expect(source.group).toBe('a');
    controller.destroy();
  });

  it('keeps default behavior (no forced position) and reorder inside a group without the option', async () => {
    const { lists, items } = setupTwoGroups();
    const controller = createDragDropController({
      getItems: () => defineItems(items, lists),
      onDrop: vi.fn(),
    });
    const manager = state.managers[0];
    const source = state.items[0];
    manager.listeners.get('dragstart')({ operation: { source } });
    const event = {
      operation: { source, target: state.items[3] },
      preventDefault: vi.fn(),
    };
    manager.listeners.get('dragover')(event);
    expect(event.preventDefault).not.toHaveBeenCalled();
    expect([...lists.b.children].map(item => item.textContent)).toEqual([
      'B1',
      'B2',
    ]);
    controller.destroy();
  });

  it('uses the configurable animation length and none with reduced motion', () => {
    document.body.innerHTML = '<ul><li>A</li></ul>';
    const element = document.querySelector('li');
    const make = () =>
      createDragDropController({
        animation: 140,
        easing: 'ease-out',
        getItems: () => [{ id: 'a', element, group: 'g', index: 0, data: {} }],
        onDrop: vi.fn(),
      });
    let controller = make();
    expect(state.items[0].transition).toEqual({
      duration: 140,
      easing: 'ease-out',
    });
    controller.destroy();
    vi.spyOn(window, 'matchMedia').mockReturnValue({ matches: true });
    state.items.length = 0;
    controller = make();
    expect(state.items[0].transition).toBeNull();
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

describe('dropping outside accepted destinations', () => {
  it('restores the piece without saving its last hovered column', async () => {
    const item = document.querySelector('li');
    const destination = document.createElement('ul');
    document.body.append(destination);
    const parent = item.parentNode;
    const onDrop = vi.fn();
    const controller = createDragDropController({
      getItems: () => [
        { id: 'a', element: item, group: 'first', index: 0, data: {} },
      ],
      getZones: () => [
        { id: 'destination', element: destination, data: { group: 'second' } },
      ],
      onDrop,
    });
    const manager = state.managers[0];
    const source = state.items[0];
    manager.listeners.get('dragstart')({ operation: { source } });
    manager.listeners.get('dragover')({
      operation: { source, target: state.zones[0] },
    });
    expect(item.parentNode).toBe(destination);
    manager.listeners.get('dragend')({
      canceled: false,
      operation: { source, target: null },
    });
    await vi.runAllTimersAsync();
    expect(item.parentNode).toBe(parent);
    expect(onDrop).not.toHaveBeenCalled();
    controller.destroy();
  });
});

it('passes the activation event before DOM moves can blur keyboard focus', () => {
  const element = document.querySelector('li');
  const data = { task: { id: 1 } };
  const onDragStart = vi.fn();
  const controller = createDragDropController({
    getItems: () => [{ id: 1, element, group: 'pending', index: 0, data }],
    onDragStart,
  });
  const manager = state.managers[0];
  const activatorEvent = new KeyboardEvent('keydown', { code: 'Space' });
  manager.dragOperation.activatorEvent = activatorEvent;
  manager.listeners.get('dragstart')({ operation: { source: state.items[0] } });
  expect(onDragStart).toHaveBeenCalledWith(data, activatorEvent);
  controller.destroy();
});
