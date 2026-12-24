<script setup>
import { computed, nextTick, ref, shallowReactive, useId, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMediaQuery } from '@vueuse/core';
import { useDragDrop } from 'dashboard/composables/useDragDrop';
import { CRM_RAISED_SURFACE } from 'dashboard/helper/crmSurface';
import Button from 'dashboard/components-next/button/Button.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import BlockLiveCard from './BlockLiveCard.vue';
import { blockLayout, resizeLayout } from '../panelWorkspace';

const props = defineProps({
  widgets: { type: Array, required: true },
  selectedId: { type: String, default: null },
  editing: Boolean,
  commonContext: { type: Object, required: true },
  panelContext: { type: Object, required: true },
  calculations: { type: Map, required: true },
  catalog: { type: Object, required: true },
  savedPanelId: { type: [String, Number], default: null },
  overrides: { type: Object, default: () => ({}) },
  widgetLimit: { type: Number, default: 1000 },
});
const emit = defineEmits([
  'edit',
  'duplicate',
  'remove',
  'reorder',
  'resize',
  'context',
  'interactionStart',
  'interactionEnd',
  'interactionCancel',
]);
const { t } = useI18n();
const mobile = useMediaQuery('(max-width: 767px)');
const reducedMotion = useMediaQuery('(prefers-reduced-motion: reduce)');
const instructionsId = useId();
const PAGE_SIZE = 12;
const page = ref(0);
const pages = computed(() =>
  Math.max(1, Math.ceil(props.widgets.length / PAGE_SIZE))
);
const pageWidgets = computed(() =>
  props.widgets.slice(page.value * PAGE_SIZE, (page.value + 1) * PAGE_SIZE)
);
watch(pages, count => {
  page.value = Math.min(page.value, count - 1);
});
watch(
  () => props.selectedId,
  id => {
    const index = props.widgets.findIndex(widget => widget.id === id);
    if (index >= 0) page.value = Math.floor(index / PAGE_SIZE);
  }
);
const WIDTHS = {
  1: '',
  2: 'md:col-span-2',
  3: 'md:col-span-3',
  4: 'md:col-span-4',
};
const HEIGHTS = {
  1: 'md:row-span-1',
  2: 'md:row-span-2',
  3: 'md:row-span-3',
  4: 'md:row-span-4',
  5: 'md:row-span-5',
  6: 'md:row-span-6',
};
const grid = ref(null);
const elements = new Map();
const listRows = shallowReactive(new Map());
const layoutFor = widget => blockLayout(widget, listRows.get(widget.id));
const resizing = ref(null);
const dragging = ref(false);
// The browser still fires a click where a dragged card is released.
const CLICK_AFTER_DRAG = 250;
let lastDragEnd = -CLICK_AFTER_DRAG;
const sizeStatus = ref('');
const edges = ['width', 'height', 'both'];
const edgeClasses = {
  width: 'end-0 top-0 bottom-3.5 w-2 cursor-ew-resize',
  height: 'start-0 end-3.5 bottom-0 h-2 cursor-ns-resize',
  both: 'end-0 bottom-0 size-[1.125rem] cursor-nwse-resize',
};
const performAction = (action, widget) => {
  if (action === 'edit') emit('edit', widget);
  else if (action === 'duplicate') emit('duplicate', widget);
  else emit('remove', widget);
};
const actions = computed(() => [
  {
    divider: true,
    items: [
      {
        action: 'edit',
        label: t('PANEL_SIMPLE.ACTIONS.edit'),
        icon: 'i-lucide-pencil',
      },
      {
        action: 'duplicate',
        label: t('PANEL_SIMPLE.ACTIONS.duplicate'),
        icon: 'i-lucide-copy',
        disabled: props.widgets.length >= props.widgetLimit,
      },
    ],
  },
  {
    items: [
      {
        action: 'delete',
        label: t('PANEL_SIMPLE.ACTIONS.remove'),
        icon: 'i-lucide-trash-2',
        disabled: props.widgets.length < 2,
      },
    ],
  },
]);
useDragDrop({
  getItems: () =>
    pageWidgets.value
      .filter(widget => props.editing && elements.has(widget.id))
      .map((widget, index) => ({
        id: widget.id,
        element: elements.get(widget.id),
        group: 'panel',
        index,
      })),
  disabled: () => !props.editing || !!resizing.value,
  onDragStart: () => {
    dragging.value = true;
    emit('interactionStart');
  },
  onDrop: result =>
    emit(
      'reorder',
      result.groups.map(item => item.id)
    ),
  onDragEnd: ({ canceled }) => {
    dragging.value = false;
    lastDragEnd = performance.now();
    if (canceled) emit('interactionCancel');
    else emit('interactionEnd');
  },
});
const openCard = (event, widget) => {
  if (!props.editing || dragging.value) return;
  if (performance.now() - lastDragEnd < CLICK_AFTER_DRAG) return;
  if (event.target.closest('button, a, input')) return;
  emit('edit', widget);
};
const rememberElement = (id, element) => {
  if (element) elements.set(id, element);
  else elements.delete(id);
};
const animatedResize = async (id, layout) => {
  const previous = new Map(
    [...elements].map(([key, element]) => [
      key,
      element.getBoundingClientRect(),
    ])
  );
  emit('resize', id, layout);
  sizeStatus.value = t('PANEL_SIMPLE.SIZE_STATUS', {
    title: props.widgets.find(widget => widget.id === id).title,
    ...layout,
  });
  await nextTick();
  if (reducedMotion.value) return;
  elements.forEach((element, key) => {
    if (key === id) return;
    const before = previous.get(key);
    if (!before) return;
    const after = element.getBoundingClientRect();
    const x = before.left - after.left;
    const y = before.top - after.top;
    if (x || y)
      element.animate([{ translate: `${x}px ${y}px` }, { translate: '0 0' }], {
        duration: 240,
        easing: 'cubic-bezier(.2,.9,.3,1)',
      });
  });
};
const startResize = (event, widget, axis) => {
  if (!props.editing || mobile.value) return;
  event.currentTarget.focus();
  event.currentTarget.setPointerCapture(event.pointerId);
  resizing.value = {
    widget: { ...widget, layout: layoutFor(widget) },
    axis,
    x: event.clientX,
    y: event.clientY,
    layout: layoutFor(widget),
  };
  emit('interactionStart');
};
const pointerResize = event => {
  const start = resizing.value;
  if (!start) return;
  const layout = resizeLayout(
    start.widget,
    start.axis,
    event.clientX - start.x,
    event.clientY - start.y,
    grid.value.clientWidth
  );
  const current = layoutFor(
    props.widgets.find(widget => widget.id === start.widget.id)
  );
  if (current.width !== layout.width || current.height !== layout.height)
    animatedResize(start.widget.id, layout);
};
const finishResize = cancel => {
  if (!resizing.value) return;
  if (cancel) emit('resize', resizing.value.widget.id, resizing.value.layout);
  resizing.value = null;
  if (cancel) emit('interactionCancel');
  else emit('interactionEnd');
};
watch(mobile, value => {
  if (value && resizing.value) finishResize(true);
});
const keyboardResize = (event, widget, edge) => {
  if (!props.editing || mobile.value || (!edge && !event.altKey)) return;
  if (event.key === 'Escape') {
    finishResize(true);
    return;
  }
  const steps = {
    ArrowLeft: [-1, 0],
    ArrowRight: [1, 0],
    ArrowUp: [0, -1],
    ArrowDown: [0, 1],
  };
  if (!steps[event.key]) return;
  event.preventDefault();
  event.stopPropagation();
  const [x, y] = steps[event.key];
  const axis = edge || (x ? 'width' : 'height');
  animatedResize(
    widget.id,
    resizeLayout(
      { ...widget, layout: layoutFor(widget) },
      axis,
      (x * (grid.value.clientWidth + 12)) / 4,
      y * 80,
      grid.value.clientWidth
    )
  );
};
</script>

<template>
  <section class="grid min-w-0 gap-3">
    <p v-if="editing" :id="instructionsId" class="sr-only">
      {{ t('PANEL_SIMPLE.KEYBOARD_HELP') }}
    </p>
    <p
      v-if="editing"
      data-testid="edit-hint"
      class="m-0 text-xs text-crm-menu-text dark:text-crm-menu-text-dark"
    >
      {{
        t(mobile ? 'PANEL_SIMPLE.EDIT_HINT_TOUCH' : 'PANEL_SIMPLE.EDIT_HINT')
      }}
    </p>
    <p class="sr-only" role="status">{{ sizeStatus }}</p>
    <div
      ref="grid"
      class="grid min-w-0 grid-cols-1 auto-rows-auto content-start gap-3 md:grid-flow-dense md:auto-rows-[4.25rem] md:grid-cols-4"
      data-testid="panel-canvas"
    >
      <article
        v-for="widget in pageWidgets"
        :key="widget.id"
        :ref="element => rememberElement(widget.id, element)"
        v-memo="[
          widget,
          editing,
          actions,
          commonContext,
          panelContext,
          calculations,
          catalog,
          savedPanelId,
          overrides,
          mobile,
          listRows.get(widget.id),
        ]"
        class="group/card relative flex min-w-0 flex-col overflow-hidden rounded-xl outline-none focus-visible:ring-2 focus-visible:ring-n-brand"
        :class="[
          CRM_RAISED_SURFACE,
          WIDTHS[layoutFor(widget).width],
          HEIGHTS[layoutFor(widget).height],
          editing &&
            'cursor-pointer touch-pan-y hover:outline hover:outline-1 hover:-outline-offset-1 hover:outline-n-slate-8',
          dragging && 'select-none',
        ]"
        :tabindex="editing ? 0 : undefined"
        :aria-label="widget.title"
        :aria-describedby="editing ? instructionsId : undefined"
        :data-canvas-block="widget.id"
        :data-width="layoutFor(widget).width"
        :data-height="layoutFor(widget).height"
        @click="openCard($event, widget)"
        @keydown="keyboardResize($event, widget)"
      >
        <BlockLiveCard
          class="h-full min-h-0 flex-1"
          :widget="widget"
          :definition="
            widget.filter_scope === 'custom' ? commonContext : panelContext
          "
          :calculations="calculations"
          :catalog="catalog"
          :saved-panel-id="savedPanelId"
          :overrides="widget.filter_scope === 'custom' ? {} : overrides"
          @context="$emit('context', $event)"
          @list-rows="(id, rows) => listRows.set(id, rows)"
        />
        <div v-if="editing" class="absolute end-1 top-0.5">
          <MenuPopover
            :menu-sections="actions"
            :label="t('PANEL_WORKSPACE.ACTIONS_FOR', { name: widget.title })"
            chat-menu
            @action="performAction($event.action, widget)"
          >
            <template #trigger="{ open, toggle }">
              <Button
                type="button"
                intent="tertiary"
                size="sm"
                icon="i-lucide-ellipsis"
                :aria-label="
                  t('PANEL_WORKSPACE.ACTIONS_FOR', { name: widget.title })
                "
                :aria-expanded="open"
                @click="toggle"
              />
            </template>
          </MenuPopover>
        </div>
        <template v-if="editing && !mobile">
          <button
            v-for="edge in edges"
            :key="edge"
            type="button"
            data-no-drag
            class="absolute hidden min-w-0 rounded border-0 bg-transparent p-0 focus-visible:bg-n-brand/15 focus-visible:outline focus-visible:outline-n-brand md:block"
            :class="edgeClasses[edge]"
            :aria-label="
              t(`PANEL_SIMPLE.RESIZE.${edge}`, { title: widget.title })
            "
            @pointerdown.stop.prevent="startResize($event, widget, edge)"
            @pointermove="pointerResize"
            @pointerup="finishResize(false)"
            @pointercancel="finishResize(true)"
            @keydown.stop="keyboardResize($event, widget, edge)"
          >
            <span
              v-if="edge === 'both'"
              class="absolute bottom-1 end-1 size-2 rounded-ee-sm border-b-2 border-e-2 border-crm-menu-muted opacity-60 group-hover/card:opacity-100"
            />
          </button>
        </template>
      </article>
    </div>
    <nav
      v-if="pages > 1"
      class="flex items-center justify-center gap-3"
      :aria-label="t('PANEL_WORKSPACE.BLOCK_PAGES')"
    >
      <Button
        intent="secondary"
        size="sm"
        :label="t('PANEL_WORKSPACE.PREVIOUS')"
        :disabled="page === 0"
        @click="page--"
      />
      <span
        class="text-xs text-crm-menu-text dark:text-crm-menu-text-dark"
        role="status"
        >{{ t('PANEL_WORKSPACE.PAGE', { page: page + 1, total: pages }) }}</span
      >
      <Button
        intent="secondary"
        size="sm"
        :label="t('PANEL_WORKSPACE.NEXT')"
        :disabled="page + 1 >= pages"
        @click="page++"
      />
    </nav>
  </section>
</template>
