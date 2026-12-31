<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import CompactTableActions from './CompactTableActions.vue';
import TableSlot from './CompactTableSlot';
import CompactTableSubtitle from './CompactTableSubtitle.vue';

const props = defineProps({
  row: { type: Object, default: null },
  group: { type: [String, Number], default: null },
  count: { type: Number, default: 0 },
  rowKey: { type: String, required: true },
  cellSlots: { type: Object, required: true },
  slotNames: { type: String, required: true },
  primary: { type: Object, required: true },
  secondary: { type: Array, required: true },
  responsive: { type: Boolean, default: false },
  contentSized: { type: Boolean, default: false },
  columnClass: { type: Function, required: true },
  subtitleColumns: { type: Array, default: () => [] },
  clickable: { type: Boolean, default: false },
  selectable: { type: Boolean, default: false },
  revealSelection: { type: Boolean, default: false },
  selected: { type: Boolean, default: false },
  selectLabel: { type: String, default: undefined },
  bodyCell: { type: String, required: true },
  background: { type: String, required: true },
  nameOffset: { type: String, required: true },
  nameShadow: { type: String, required: true },
  actionsShadow: { type: String, required: true },
  hasActions: { type: Boolean, default: false },
  expandable: { type: Boolean, default: false },
  expanded: { type: Boolean, default: false },
  expandLabel: { type: String, default: '' },
  forceActionsMenu: { type: Boolean, default: false },
  actions: { type: Array, default: () => [] },
  actionsLabel: { type: String, required: true },
  cellValue: { type: Function, required: true },
});
const emit = defineEmits(['rowClick', 'toggleRow', 'toggleExpand', 'action']);
const { t } = useI18n();
const hasSlot = name => props.slotNames.split(',').includes(name);
const columnCount = computed(
  () =>
    props.secondary.length +
    1 +
    Number(props.selectable) +
    Number(props.expandable) +
    Number(props.hasActions)
);
// An expandable row also opens by clicking it; links and controls keep theirs.
const onRowClick = event => {
  if (
    props.expandable &&
    !event.target.closest('a, button, input, select, textarea, label')
  )
    emit('toggleExpand', props.row);
  emit('rowClick', props.row);
};
const MAX_WIDTH = { 12: 'max-w-48', 16: 'max-w-64' };
</script>

<template>
  <tr v-if="group">
    <td
      :colspan="columnCount"
      class="border-0 px-3 pb-2 pt-5 text-ctl font-medium text-n-slate-12"
    >
      <span class="sticky start-3 inline-flex">
        <TableSlot
          :cell-slots="cellSlots"
          name="group"
          :group="group"
          :count="count"
        >
          {{ group }} {{ count }}
        </TableSlot>
      </span>
    </td>
  </tr>
  <template v-else>
    <tr
      class="group group/row"
      :class="{ 'cursor-pointer': clickable || expandable }"
      :data-row-key="row[rowKey]"
      :aria-selected="selectable ? selected : undefined"
      :tabindex="clickable ? 0 : undefined"
      @click="onRowClick"
      @keydown.enter.self="clickable && emit('rowClick', row)"
    >
      <td
        v-if="selectable"
        class="sticky start-0 z-[1]"
        :class="[bodyCell, background]"
        @click.stop
      >
        <Checkbox
          :class="
            revealSelection && !selected
              ? 'opacity-0 group-hover/row:opacity-100 group-focus-within/row:opacity-100 [@media(hover:none)]:opacity-100'
              : ''
          "
          :model-value="selected"
          :aria-label="selectLabel"
          @change="
            emit('toggleRow', {
              id: row[rowKey],
              value: $event.target.checked,
            })
          "
        />
      </td>
      <td
        class="sticky z-[1]"
        :class="[
          bodyCell,
          columnClass(primary, true),
          { '!py-1.5': responsive && subtitleColumns.length },
          nameOffset,
          nameShadow,
          background,
        ]"
      >
        <div class="flex min-w-0 items-center gap-2.5">
          <div
            v-if="hasSlot('leading-action')"
            class="flex shrink-0"
            @click.stop
          >
            <TableSlot
              :cell-slots="cellSlots"
              name="leading-action"
              :row="row"
            />
          </div>
          <!-- A real button opens the row: its click reaches the row handler. -->
          <component
            :is="clickable ? 'button' : 'div'"
            :type="clickable ? 'button' : undefined"
            class="flex w-full min-w-0 items-center gap-2.5 rounded-md p-0 text-start text-ctl"
          >
            <span v-if="hasSlot('leading')" class="flex shrink-0">
              <TableSlot
                :cell-slots="cellSlots"
                name="leading"
                :row="row"
                :size="24"
              />
            </span>
            <!-- The note gives way first: the name is only cut when it does not fit alone. -->
            <span class="flex min-w-0 flex-col gap-0.5">
              <span class="flex min-w-0 items-baseline gap-2 overflow-hidden">
                <span
                  class="max-w-full shrink-0 truncate font-medium text-n-slate-12"
                >
                  <TableSlot :cell-slots="cellSlots" name="title" :row="row">
                    {{ cellValue(row, primary) }}
                  </TableSlot>
                </span>
                <TableSlot
                  :cell-slots="cellSlots"
                  name="title-note"
                  :row="row"
                />
              </span>
              <CompactTableSubtitle
                v-if="responsive"
                :columns="subtitleColumns"
                :row="row"
              />
            </span>
          </component>
        </div>
      </td>
      <td
        v-for="column in secondary"
        :key="column.key"
        class="text-n-slate-11"
        :class="[
          bodyCell,
          columnClass(column),
          background,
          column.numeric ? 'text-end' : '',
        ]"
      >
        <div
          :class="
            contentSized && !column.grow
              ? ['w-max min-w-full', MAX_WIDTH[column.maxWidth]]
              : ''
          "
        >
          <TableSlot
            :cell-slots="cellSlots"
            :name="`cell-${column.key}`"
            :row="row"
            :column="column"
          >
            <span
              v-if="cellValue(row, column) !== null"
              class="block"
              :class="[
                responsive && !column.name ? 'whitespace-nowrap' : 'truncate',
                { 'tabular-nums': column.numeric || column.tabular },
              ]"
            >
              {{ cellValue(row, column) }}
            </span>
            <span v-else class="sr-only">{{ t('GENERAL.TABLE.NO_DATA') }}</span>
          </TableSlot>
        </div>
      </td>
      <td v-if="expandable" :class="[bodyCell, background]">
        <button
          type="button"
          class="flex size-6 items-center justify-center rounded-md p-0 text-n-slate-10 hover:text-n-slate-12 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
          :aria-expanded="expanded"
          :aria-label="expandLabel"
          @click.stop="emit('toggleExpand', row)"
        >
          <span
            aria-hidden="true"
            class="size-4 shrink-0"
            :class="expanded ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'"
          />
        </button>
      </td>
      <td
        v-if="hasActions"
        class="sticky end-0 z-[1]"
        :class="[bodyCell, background, actionsShadow]"
        @click.stop
      >
        <CompactTableActions
          v-if="actions?.length"
          :force-menu="forceActionsMenu"
          :items="actions"
          :label="actionsLabel"
          @action="emit('action', { row, action: $event.action })"
        />
      </td>
    </tr>
    <tr v-if="expandable && expanded">
      <td
        :colspan="columnCount"
        class="border-0 border-b border-solid border-n-weak bg-n-surface-1 p-0"
      >
        <TableSlot :cell-slots="cellSlots" name="expanded" :row="row" />
      </td>
    </tr>
  </template>
</template>
