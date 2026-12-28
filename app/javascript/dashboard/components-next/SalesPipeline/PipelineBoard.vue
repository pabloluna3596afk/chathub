<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDragDrop } from 'dashboard/composables/useDragDrop';
import {
  compareOpportunities,
  movedOpportunity,
  DEFAULT_OPPORTUNITY_SORT,
} from 'dashboard/helper/opportunityOrder';
import { CRM_COUNTER_SURFACE } from 'dashboard/helper/crmSurface';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { formatCurrencyAmount } from 'dashboard/constants/billing';
import OpportunityCard from './OpportunityCard.vue';
import StageBadge from './StageBadge.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';

const props = defineProps({
  columns: { type: Array, required: true },
  sortOrder: { type: String, default: DEFAULT_OPPORTUNITY_SORT },
  selectedId: { type: Number, default: null },
  inboxes: { type: Array, default: () => [] },
  disabled: { type: Boolean, default: false },
  canDelete: { type: Boolean, default: false },
});
const emit = defineEmits(['open', 'navigate', 'action', 'loadMore', 'drop']);
const { t } = useI18n();
const root = ref(null);
const mobileTabs = ref(null);
const desktopScroller = ref(null);
const draftColumns = ref([]);
const dragging = ref(false);
const dropStageId = ref(null);
let dragMovementAt;
const mobileStage = ref(0);
const money = value => formatCurrencyAmount(Number(value), 'USD');
const copyColumns = () =>
  props.columns.map(column => ({
    ...column,
    opportunities: [...column.opportunities].sort(
      compareOpportunities(props.sortOrder)
    ),
  }));
watch(
  () => props.columns,
  () => {
    if (!dragging.value) draftColumns.value = copyColumns();
  },
  { deep: true, immediate: true }
);
watch(
  () => props.disabled,
  value => {
    if (!value && !dragging.value) draftColumns.value = copyColumns();
  }
);
const mobileColumn = computed(
  () => draftColumns.value[mobileStage.value] || draftColumns.value[0]
);
const stageTabs = computed(() =>
  draftColumns.value.map((column, index) => ({
    label: `${column.name} (${column.count})`,
    value: index,
    id: `sales-stage-${column.id}`,
    attention: dragging.value && dropStageId.value === column.id,
    attentionLabel: t('SALES_PIPELINE.MOVE'),
  }))
);
const columnLabel = column =>
  t('SALES_PIPELINE.COLUMN_LABEL', { name: column.name, count: column.count });
const openOpportunity = id => {
  if (!dragging.value) emit('open', id);
};
const visibleLists = () =>
  [...root.value.querySelectorAll('ul[data-stage-id]')].filter(
    element => element.getClientRects().length
  );
const columnForList = element =>
  draftColumns.value.find(
    column => column.id === Number(element.dataset.stageId)
  );
const onDrop = ({ id, data, fromGroup, toGroup }) => {
  const sourceStage = props.columns.find(column => column.id === fromGroup);
  const targetStage = props.columns.find(column => column.id === toGroup);
  if (
    !sourceStage ||
    !targetStage ||
    sourceStage.id === targetStage.id ||
    sourceStage.kind !== 'open' ||
    props.disabled
  )
    return;
  if (targetStage.kind === 'open') {
    const source = draftColumns.value.find(column => column.id === fromGroup);
    const target = draftColumns.value.find(column => column.id === toGroup);
    source.opportunities = source.opportunities.filter(row => row.id !== id);
    target.opportunities = [
      movedOpportunity(data.opportunity, targetStage, dragMovementAt),
      ...target.opportunities,
    ].sort(compareOpportunities(props.sortOrder));
  }
  emit('drop', { opportunity: data.opportunity, sourceStage, targetStage });
};
useDragDrop({
  disabled: () => props.disabled,
  reorderWithinGroup: false,
  dropPosition: ({ source, group }) => {
    const column = draftColumns.value.find(item => item.id === group);
    const moving = movedOpportunity(
      source.data.opportunity,
      column,
      dragMovementAt
    );
    const rows = column.opportunities.filter(item => item.id !== moving.id);
    const index = rows.findIndex(
      item => compareOpportunities(props.sortOrder)(moving, item) < 0
    );
    return index < 0 ? rows.length : index;
  },
  animation: 140,
  easing: 'cubic-bezier(.2,0,0,1)',
  getItems: () =>
    visibleLists().flatMap(element => {
      const column = columnForList(element);
      if (column.kind !== 'open') return [];
      return [...element.children].map((piece, index) => {
        const opportunity = column.opportunities.find(
          row => row.id === Number(piece.dataset.opportunityId)
        );
        return {
          id: opportunity.id,
          element: piece,
          activator: piece.querySelector('[data-drag-trigger]'),
          index,
          group: column.id,
          data: { opportunity },
        };
      });
    }),
  getZones: () => {
    const lists = visibleLists();
    const zones = lists
      .filter(
        element =>
          columnForList(element).kind !== 'open' || !element.children.length
      )
      .map(element => ({
        id: `stage:${element.dataset.stageId}`,
        element,
        data: { group: Number(element.dataset.stageId) },
      }));
    if (mobileTabs.value?.$el.getClientRects().length) {
      const container = lists[0];
      mobileTabs.value.$el
        .querySelectorAll('[role="tab"]')
        .forEach((element, index) => {
          zones.push({
            id: `tab:${draftColumns.value[index].id}`,
            element,
            container,
            data: { group: draftColumns.value[index].id },
          });
        });
    }
    return zones;
  },
  accessibility: {
    screenReaderInstructions: {
      draggable: t('SALES_PIPELINE.DRAG_INSTRUCTIONS'),
    },
    announcements: {
      dragstart: () => t('SALES_PIPELINE.DRAG_STARTED'),
      dragend: event =>
        t(
          event.canceled
            ? 'SALES_PIPELINE.DRAG_CANCELED'
            : 'SALES_PIPELINE.DRAG_FINISHED'
        ),
    },
  },
  onDragStart: () => {
    dragMovementAt = Date.now() / 1000;
    dragging.value = true;
  },
  onDragOver: ({ group }) => {
    dropStageId.value = group;
  },
  onDrop,
  onDragEnd: ({ canceled }) => {
    dragging.value = false;
    dropStageId.value = null;
    if (canceled) draftColumns.value = copyColumns();
  },
});
const dragItemClasses =
  'list-none rounded-lg [&[data-dnd-placeholder]]:!opacity-100 [&[data-dnd-placeholder]]:bg-n-alpha-2 [&[data-dnd-placeholder]>article]:opacity-0 [&[data-dnd-dragging]]:shadow-2xl';
const scrollNext = () =>
  desktopScroller.value.scrollBy({
    left: desktopScroller.value.clientWidth * (document.dir === 'rtl' ? -1 : 1),
    behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches
      ? 'auto'
      : 'smooth',
  });
const focusStage = async stageId => {
  mobileStage.value = props.columns.findIndex(column => column.id === stageId);
  await nextTick();
  const heading = [
    ...root.value.querySelectorAll(`[data-stage-heading="${stageId}"]`),
  ].find(element => element.getClientRects().length);
  const target =
    heading || root.value.querySelector('[role="tab"][aria-selected="true"]');
  target?.focus({ preventScroll: true });
  target?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
};
defineExpose({ focusStage });
</script>

<template>
  <div ref="root" class="min-w-0 max-w-full md:max-w-none md:-me-6">
    <div class="md:hidden flex flex-col gap-3 min-w-0">
      <!-- The switcher scrolls by itself and keeps the chosen stage in sight. -->
      <TabBar
        ref="mobileTabs"
        :tabs="stageTabs"
        :initial-active-tab="mobileStage"
        :tab-list-label="$t('SALES_PIPELINE.STAGE')"
        @tab-changed="mobileStage = $event.value"
      />
      <template v-if="mobileColumn">
        <div
          class="flex items-baseline justify-between border-b border-n-weak pb-2"
        >
          <span class="text-[0.8125rem] text-n-slate-12"
            >{{ mobileColumn.name }}
            <span :class="CRM_COUNTER_SURFACE">{{
              mobileColumn.count
            }}</span></span
          >
          <span
            class="text-[0.8125rem] font-medium tabular-nums text-n-slate-11"
            >{{ money(mobileColumn.amountTotal) }}</span
          >
        </div>
        <ul
          class="flex flex-col gap-3 min-h-12 list-none p-0 m-0"
          :aria-label="columnLabel(mobileColumn)"
          :data-stage-id="mobileColumn.id"
        >
          <li
            v-for="opportunity in mobileColumn.opportunities"
            :key="opportunity.id"
            :data-opportunity-id="opportunity.id"
            :class="dragItemClasses"
          >
            <OpportunityCard
              :opportunity="opportunity"
              :sort-order="sortOrder"
              :stages="columns"
              :selected="opportunity.id === selectedId"
              :inbox="inboxes.find(inbox => inbox.id === opportunity.inboxId)"
              :disabled="disabled"
              :can-delete="canDelete"
              @open="openOpportunity"
              @navigate="emit('navigate', $event)"
              @action="emit('action', $event)"
            />
          </li>
        </ul>
        <p
          v-if="!mobileColumn.opportunities.length"
          class="py-6 text-center text-sm text-n-slate-11"
        >
          {{ $t('SALES_PIPELINE.EMPTY_COLUMN') }}
        </p>
        <Button
          v-if="
            mobileColumn.count > mobileColumn.opportunities.length &&
            mobileColumn.hasMore !== false
          "
          intent="tertiary"
          :disabled="mobileColumn.loading"
          :is-loading="mobileColumn.loading"
          :label="$t('SALES_PIPELINE.LOAD_MORE')"
          @click="emit('loadMore', mobileColumn.id)"
        />
      </template>
    </div>
    <div class="relative hidden md:flex items-start gap-2">
      <Button
        v-if="columns.length > 1"
        v-tooltip.bottom="{
          content: $t('SALES_PIPELINE.MORE_COLUMNS'),
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        }"
        class="absolute end-1 -top-10 z-10"
        intent="tertiary"
        icon="i-lucide-chevron-right"
        :aria-label="$t('SALES_PIPELINE.MORE_COLUMNS')"
        @click="scrollNext"
      />
      <div
        ref="desktopScroller"
        class="order-1 flex flex-1 min-w-0 gap-3 overflow-x-auto pb-3"
        :aria-label="$t('SALES_PIPELINE.BOARD')"
      >
        <section
          v-for="column in draftColumns"
          :key="column.id"
          class="w-[14.5rem] shrink-0 rounded-lg p-2 min-w-0"
          :class="dropStageId === column.id ? 'bg-n-alpha-1' : 'bg-transparent'"
        >
          <div class="mb-2 flex min-h-6 items-center gap-1.5">
            <h2
              :data-stage-heading="column.id"
              tabindex="-1"
              class="m-0 flex min-w-0 flex-1 items-center"
            >
              <StageBadge :stage="column" />
            </h2>
            <span :class="CRM_COUNTER_SURFACE">{{ column.count }}</span>
            <span
              class="ms-auto text-[0.8125rem] font-medium tabular-nums text-n-slate-11"
              >{{ money(column.amountTotal) }}</span
            >
          </div>
          <ul
            class="flex flex-col gap-3 min-h-12 list-none p-0 m-0"
            :aria-label="columnLabel(column)"
            :data-stage-id="column.id"
          >
            <li
              v-for="opportunity in column.opportunities"
              :key="opportunity.id"
              :data-opportunity-id="opportunity.id"
              :class="dragItemClasses"
            >
              <OpportunityCard
                :opportunity="opportunity"
                :sort-order="sortOrder"
                :stages="columns"
                :selected="opportunity.id === selectedId"
                :inbox="inboxes.find(inbox => inbox.id === opportunity.inboxId)"
                :disabled="disabled"
                :can-delete="canDelete"
                @open="openOpportunity"
                @navigate="emit('navigate', $event)"
                @action="emit('action', $event)"
              />
            </li>
          </ul>
          <p
            v-if="!column.opportunities.length"
            class="text-xs text-n-slate-11 py-6 text-center"
          >
            {{ $t('SALES_PIPELINE.EMPTY_COLUMN') }}
          </p>
          <Button
            v-if="
              column.count > column.opportunities.length &&
              column.hasMore !== false
            "
            class="mt-3"
            intent="tertiary"
            :disabled="column.loading"
            :is-loading="column.loading"
            :label="$t('SALES_PIPELINE.LOAD_MORE')"
            @click="emit('loadMore', column.id)"
          />
        </section>
      </div>
    </div>
  </div>
</template>
