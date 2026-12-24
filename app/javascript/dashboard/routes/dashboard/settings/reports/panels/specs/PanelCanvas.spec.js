import { ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import workspace from 'dashboard/i18n/locale/en/panelWorkspace.json';
import report from 'dashboard/i18n/locale/en/report.json';
import PanelCanvas from '../components/PanelCanvas.vue';
import { newBlock } from '../panelBlocks';
const mocks = vi.hoisted(() => ({ options: null }));
vi.mock('dashboard/composables/useDragDrop', () => ({
  useDragDrop: options => {
    mocks.options = options;
  },
}));
vi.mock('@vueuse/core', () => ({ useMediaQuery: () => ref(false) }));

it('enables whole-card dragging and keyboard resizing while keeping nested controls separate', async () => {
  const widgets = [
    { ...newBlock('number'), id: 'one', title: 'Count' },
    { ...newBlock('bars'), id: 'two', title: 'Daily' },
  ];
  const wrapper = mount(PanelCanvas, {
    props: {
      widgets,
      editing: true,
      commonContext: {},
      panelContext: {},
      calculations: new Map(),
      catalog: {},
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...workspace, ...report } },
        }),
      ],
      stubs: { BlockLiveCard: true, Icon: true, MenuPopover: true },
    },
  });
  const card = wrapper.get('[data-canvas-block="one"]');
  expect(mocks.options.getItems()[0].element).toBe(card.element);
  expect(mocks.options.getItems()[0]).not.toHaveProperty('activator');
  expect(mocks.options.disabled()).toBe(false);
  await card.trigger('keydown', { key: 'ArrowDown', altKey: true });
  expect(wrapper.emitted('resize').at(-1)).toEqual([
    'one',
    { width: 1, height: 3 },
  ]);
  mocks.options.onDragStart();
  mocks.options.onDrop({ groups: [{ id: 'two' }, { id: 'one' }] });
  mocks.options.onDragEnd({ canceled: false });
  expect(wrapper.emitted('reorder').at(-1)[0]).toEqual(['two', 'one']);
  expect(wrapper.emitted('interactionStart')).toHaveLength(1);
  expect(wrapper.emitted('interactionEnd')).toHaveLength(1);
  await wrapper.setProps({ editing: false });
  expect(mocks.options.disabled()).toBe(true);
  expect(mocks.options.getItems()).toEqual([]);
  expect(wrapper.findAll('[data-no-drag]')).toHaveLength(0);
  expect(card.attributes('tabindex')).toBeUndefined();
  await card.trigger('keydown', { key: 'ArrowDown', altKey: true });
  expect(wrapper.emitted('resize')).toHaveLength(1);
  await flushPromises();
  wrapper.unmount();
});

it('fits a new list to its loaded rows and keeps a height chosen by the user', async () => {
  const widget = { ...newBlock('table'), id: 'list', title: 'Agents' };
  const wrapper = mount(PanelCanvas, {
    props: {
      widgets: [widget],
      editing: true,
      commonContext: {},
      panelContext: {},
      calculations: new Map(),
      catalog: {},
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...workspace, ...report } },
        }),
      ],
      stubs: { BlockLiveCard: true, Icon: true, MenuPopover: true },
    },
  });
  const live = wrapper.getComponent({ name: 'BlockLiveCard' });
  live.vm.$emit('listRows', 'list', 6);
  await flushPromises();
  expect(wrapper.get('[data-canvas-block]').attributes('data-height')).toBe(
    '3'
  );
  live.vm.$emit('listRows', 'list', 2);
  await flushPromises();
  expect(wrapper.get('[data-canvas-block]').attributes('data-height')).toBe(
    '2'
  );
  await wrapper.setProps({
    widgets: [{ ...widget, layout: { width: 2, height: 5 } }],
  });
  expect(wrapper.get('[data-canvas-block]').attributes('data-height')).toBe(
    '5'
  );
  wrapper.unmount();
});

it('updates the menu of an untouched card when removing becomes possible', async () => {
  const first = { ...newBlock('number'), id: 'one', title: 'Count' };
  const wrapper = mount(PanelCanvas, {
    props: {
      widgets: [first],
      editing: true,
      commonContext: {},
      panelContext: {},
      calculations: new Map(),
      catalog: {},
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...workspace, ...report } },
        }),
      ],
      stubs: { BlockLiveCard: true, Icon: true, MenuPopover: true },
    },
  });
  const removeDisabled = () =>
    wrapper
      .findComponent({ name: 'MenuPopover' })
      .props('menuSections')
      .at(-1)
      .items.find(item => item.action === 'delete').disabled;
  expect(removeDisabled()).toBe(true);
  await wrapper.setProps({
    widgets: [first, { ...newBlock('number'), id: 'two', title: 'Other' }],
  });
  expect(removeDisabled()).toBe(false);
  const menu = wrapper.findComponent({ name: 'MenuPopover' });
  expect(menu.props('menuSections')[0].divider).toBe(true);
  menu.vm.$emit('action', { action: 'delete' });
  expect(wrapper.emitted('remove').at(-1)).toEqual([first]);
  await wrapper.setProps({ widgets: [first] });
  expect(removeDisabled()).toBe(true);
  wrapper.unmount();
});

it('opens a card with a click only while editing, not after dragging it', async () => {
  const widget = { ...newBlock('number'), id: 'one', title: 'Count' };
  const now = vi.spyOn(performance, 'now').mockReturnValue(10000);
  const wrapper = mount(PanelCanvas, {
    props: {
      widgets: [widget],
      editing: false,
      commonContext: {},
      panelContext: {},
      calculations: new Map(),
      catalog: {},
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...workspace, ...report } },
        }),
      ],
      stubs: { BlockLiveCard: true, Icon: true, MenuPopover: true },
    },
  });
  const card = wrapper.get('[data-canvas-block="one"]');
  await card.trigger('click');
  expect(wrapper.emitted('edit')).toBeUndefined();
  expect(wrapper.find('[data-testid="edit-hint"]').exists()).toBe(false);

  await wrapper.setProps({ editing: true });
  expect(wrapper.find('[data-testid="edit-hint"]').exists()).toBe(true);
  await card.trigger('click');
  expect(wrapper.emitted('edit')).toEqual([[widget]]);

  await wrapper.get('[data-no-drag]').trigger('click');
  mocks.options.onDragStart();
  mocks.options.onDragEnd({ canceled: false });
  await card.trigger('click');
  expect(wrapper.emitted('edit')).toHaveLength(1);
  now.mockReturnValue(11000);
  await card.trigger('click');
  expect(wrapper.emitted('edit')).toHaveLength(2);
  now.mockRestore();
  wrapper.unmount();
});
