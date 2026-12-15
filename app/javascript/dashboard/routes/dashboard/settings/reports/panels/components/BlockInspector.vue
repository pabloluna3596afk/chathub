<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useContactOwner } from 'dashboard/composables/useContactOwner';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import BlockChoices from './BlockChoices.vue';
import BlockFilters from './BlockFilters.vue';
import CalculationEditor from './CalculationEditor.vue';
import {
  BLOCK_TYPES,
  BLOCK_COLORS,
  BLOCK_SOURCES,
  needsGroup,
  missingStep,
  blockCalculations,
  blockGroups,
  blockDates,
  groupLabel,
  calculationKey as blockCalculationKey,
} from '../panelBlocks';
const props = defineProps({
  widget: { type: Object, required: true },
  catalog: { type: Object, required: true },
  channels: { type: Array, required: true },
  openStep: { type: Number, default: null },
  panel: { type: Object, required: true },
});
const emit = defineEmits([
  'update:widget',
  'update:openStep',
  'update:calculations',
  'remove',
]);
const { t } = useI18n();
const { contactOwnerEnabled } = useContactOwner();
const block = computed(() => props.widget.block);
const update = changes =>
  emit('update:widget', { ...props.widget, ...changes });
const configure = changes => update({ block: { ...block.value, ...changes } });
const advance = step => emit('update:openStep', step);
const calculations = computed(() =>
  blockCalculations(props.catalog, block.value.data_source, t)
);
const calculationKey = computed(() => blockCalculationKey(block.value));
const calculation = computed(() =>
  calculations.value.find(option => option.value === calculationKey.value)
);
const sources = computed(() =>
  Object.entries(BLOCK_SOURCES)
    .filter(
      ([key]) =>
        ['attributes', 'calculated'].includes(key) ||
        props.catalog.sources?.[key]
    )
    .map(([value, icon]) => ({
      value,
      icon,
      label: t(`PANEL_BLOCKS.SOURCES.${value}`),
      hint: t(`PANEL_BLOCKS.SOURCE_HINTS.${value}`),
    }))
);
const groups = computed(() =>
  blockGroups(props.catalog, block.value, contactOwnerEnabled.value).map(
    value => ({
      value,
      label: groupLabel(value, props.catalog, t),
      suggested:
        block.value.kind === 'line'
          ? ['day', 'week', 'month'].includes(value)
          : !['day', 'week', 'month'].includes(value),
    })
  )
);
const dates = computed(() => blockDates(props.catalog, block.value, t));
const dateKey = computed(() =>
  props.widget.date_basis === 'attribute'
    ? props.widget.date_attribute
    : props.widget.date_basis
);
const chooseDate = value =>
  update({
    date_basis: value.startsWith('ca:') ? 'attribute' : value,
    date_attribute: value.startsWith('ca:') ? value : undefined,
  });
const steps = computed(() => [
  {
    number: 1,
    done: !!block.value.data_source,
    summary: block.value.data_source
      ? t(`PANEL_BLOCKS.SOURCES.${block.value.data_source}`)
      : t('PANEL_BLOCKS.UNSELECTED'),
  },
  {
    number: 2,
    done: !!calculation.value,
    summary: calculation.value?.label || t('PANEL_BLOCKS.UNSELECTED'),
  },
  {
    number: 3,
    done: !needsGroup(block.value) || !!block.value.group,
    summary: !needsGroup(block.value)
      ? t('PANEL_BLOCKS.NO_GROUP')
      : (block.value.group &&
          groupLabel(block.value.group, props.catalog, t)) ||
        t('PANEL_BLOCKS.UNSELECTED'),
  },
  {
    number: 4,
    done: true,
    summary: t(
      `PANEL_BLOCKS.${props.widget.filter_scope === 'panel' ? 'PANEL_SCOPE' : 'OWN_SCOPE'}`
    ),
  },
  {
    number: 5,
    done: true,
    summary: `${t(`PANEL_BLOCKS.COLORS.${block.value.color}`)} · ${t(block.value.goal ? 'PANEL_BLOCKS.WITH_GOAL' : 'PANEL_BLOCKS.NO_GOAL')}`,
  },
]);
const chooseSource = source => {
  update({
    block: {
      ...block.value,
      data_source: source,
      calculation: null,
      attribute_id: null,
      operation: null,
      group: null,
    },
    date_basis: source === 'appointments' ? 'appointment_start' : 'event',
    date_attribute: undefined,
  });
  advance(2);
};
const chooseCalculation = key => {
  const option = calculations.value.find(item => item.value === key);
  const next = {
    ...block.value,
    calculation: option.calculation || null,
    attribute_id: option.attribute_id || null,
    operation: option.operation || null,
    decimals:
      block.value.data_source === 'calculated' ? 2 : block.value.decimals,
  };
  if (
    !blockGroups(props.catalog, next, contactOwnerEnabled.value).includes(
      next.group
    )
  )
    next.group = null;
  const field = props.catalog.attributes?.find(
    item => item.id === next.attribute_id
  );
  const nextDates = blockDates(props.catalog, next, t);
  const currentAxis =
    next.data_source === 'calculated' && !block.value.calculation
      ? nextDates[0].value
      : dateKey.value;
  const axis = field?.date_axis
    ? `ca:${field.key}`
    : nextDates.find(item => item.value === currentAxis)?.value ||
      nextDates[0].value;
  update({
    block: next,
    date_basis: axis.startsWith('ca:') ? 'attribute' : axis,
    date_attribute: axis.startsWith('ca:') ? axis : undefined,
  });
  advance(needsGroup(next) && !next.group ? 3 : 4);
};
const chooseScope = scope => {
  update(
    scope === 'custom'
      ? {
          filter_scope: scope,
          filters: props.widget.filters || [...props.panel.filters],
          date_preset: props.widget.date_preset || props.panel.date_preset,
          custom_since: props.widget.custom_since ?? props.panel.custom_since,
          custom_until: props.widget.custom_until ?? props.panel.custom_until,
        }
      : { filter_scope: scope }
  );
  advance(scope === 'custom' ? 4 : 5);
};
const chooseType = kind => {
  const next = {
    ...props.widget,
    block: { ...block.value, kind },
    size: { number: 'sm', text: 'full' }[kind] || 'md',
  };
  emit('update:widget', next);
  advance(missingStep(next));
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <h2 class="m-0 text-xs font-semibold uppercase text-n-slate-11">
      {{ t('PANEL_BLOCKS.BLOCK') }}
    </h2>
    <Input
      :model-value="widget.title"
      :label="t('PANEL_BLOCKS.TITLE')"
      @update:model-value="
        update({ title: $event, block: { ...block, auto_title: false } })
      "
    />
    <h3 class="m-0 text-sm font-medium">{{ t('PANEL_BLOCKS.TYPE') }}</h3>
    <div class="flex flex-wrap gap-1.5">
      <Button
        v-for="type in BLOCK_TYPES"
        :key="type.kind"
        size="xs"
        :icon="type.icon"
        :intent="block.kind === type.kind ? 'primary' : 'secondary'"
        :label="t(`PANEL_BLOCKS.TYPES.${type.kind}`)"
        :aria-pressed="block.kind === type.kind"
        @click="chooseType(type.kind)"
      />
    </div>
    <p
      v-if="block.kind === 'text'"
      class="rounded-lg bg-n-alpha-2 p-3 text-sm text-n-slate-11"
    >
      {{ t('PANEL_BLOCKS.TEXT_HINT') }}
    </p>
    <template v-else>
      <h3 class="m-0 mt-1 text-sm font-medium">
        {{ t('PANEL_BLOCKS.CONFIGURE') }}
      </h3>
      <section
        v-for="step in steps"
        :key="step.number"
        class="overflow-hidden rounded-lg border border-n-weak"
      >
        <button
          type="button"
          class="flex w-full items-center gap-2.5 p-3 text-start hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-n-brand"
          :aria-expanded="openStep === step.number"
          :aria-controls="`block-step-${step.number}`"
          @click="advance(openStep === step.number ? null : step.number)"
        >
          <span
            class="flex size-6 shrink-0 items-center justify-center rounded-full text-xs font-semibold"
            :class="
              openStep === step.number
                ? 'bg-n-brand text-white'
                : step.done
                  ? 'bg-n-teal-2 text-n-teal-11'
                  : 'bg-n-alpha-2 text-n-slate-11'
            "
          >
            {{ step.done && openStep !== step.number ? '✓' : step.number }}
          </span>
          <span class="min-w-0 flex-1">
            <span class="block text-sm font-medium">
              {{ t(`PANEL_BLOCKS.STEPS.${step.number}`) }}
            </span>
            <span
              class="block truncate text-xs text-n-slate-11"
              :title="step.summary"
            >
              {{ step.summary }}
            </span>
          </span>
          <Icon
            :icon="
              openStep === step.number
                ? 'i-lucide-chevron-up'
                : 'i-lucide-chevron-down'
            "
            class="size-4 shrink-0 text-n-slate-11"
          />
        </button>
        <div
          v-if="openStep === step.number"
          :id="`block-step-${step.number}`"
          class="grid gap-2 border-t border-n-weak p-3"
        >
          <BlockChoices
            v-if="step.number === 1"
            :options="sources"
            :model-value="block.data_source"
            grid
            @update:model-value="chooseSource"
          />
          <template v-else-if="step.number === 2">
            <p v-if="!block.data_source" class="m-0 text-sm text-n-slate-11">
              {{ t('PANEL_BLOCKS.CHOOSE_SOURCE') }}
            </p>
            <p
              v-if="block.data_source === 'attributes'"
              class="m-0 text-xs text-n-slate-11"
            >
              {{ t('PANEL_BLOCKS.ATTRIBUTE_HINT') }}
            </p>
            <BlockChoices
              :options="calculations"
              :model-value="calculationKey"
              @update:model-value="chooseCalculation"
            />
            <CalculationEditor
              v-if="['attributes', 'calculated'].includes(block.data_source)"
              :catalog="catalog"
              :definitions="panel.calculations || []"
              @update:definitions="emit('update:calculations', $event)"
            />
          </template>
          <template v-else-if="step.number === 3">
            <BlockChoices
              v-if="needsGroup(block)"
              :options="groups"
              :model-value="block.group"
              grid
              @update:model-value="
                configure({ group: $event });
                advance(4);
              "
            />
            <p v-else class="m-0 text-sm text-n-slate-11">
              {{ t('PANEL_BLOCKS.NO_GROUP') }}
            </p>
          </template>
          <template v-else-if="step.number === 4">
            <BlockChoices
              :model-value="widget.filter_scope"
              :options="[
                {
                  value: 'panel',
                  label: t('PANEL_BLOCKS.PANEL_SCOPE'),
                  hint: t('PANEL_BLOCKS.PANEL_SCOPE_HINT'),
                },
                {
                  value: 'custom',
                  label: t('PANEL_BLOCKS.OWN_SCOPE'),
                  hint: t('PANEL_BLOCKS.OWN_SCOPE_HINT'),
                },
              ]"
              @update:model-value="chooseScope"
            />
            <BlockFilters
              v-if="widget.filter_scope === 'custom'"
              :model-value="widget"
              :channels="channels"
              @update:model-value="emit('update:widget', $event)"
            />
            <template v-if="dates.length > 1">
              <span class="text-xs text-n-slate-11">{{
                t('PANEL_BLOCKS.DATE_BASIS')
              }}</span>
              <BlockChoices
                :model-value="dateKey"
                :options="dates"
                @update:model-value="chooseDate"
              />
            </template>
            <Button
              intent="secondary"
              :label="t('PANEL_BLOCKS.CONTINUE')"
              @click="advance(5)"
            />
          </template>
          <template v-else>
            <span class="text-xs text-n-slate-11">{{
              t('PANEL_BLOCKS.COLOR')
            }}</span>
            <div class="flex gap-2">
              <button
                v-for="(color, key) in BLOCK_COLORS"
                :key="key"
                type="button"
                class="size-8 rounded-lg !border-2 !border-solid focus-visible:outline focus-visible:outline-n-brand"
                :class="[
                  color.swatch,
                  block.color === key
                    ? 'border-n-slate-12'
                    : 'border-transparent',
                ]"
                :aria-label="t(`PANEL_BLOCKS.COLORS.${key}`)"
                :aria-pressed="block.color === key"
                @click="configure({ color: key })"
              />
            </div>
            <BlockChoices
              :model-value="block.goal === null ? 'none' : 'goal'"
              :options="[
                { value: 'none', label: t('PANEL_BLOCKS.NO_GOAL') },
                { value: 'goal', label: t('PANEL_BLOCKS.WITH_GOAL') },
              ]"
              grid
              @update:model-value="
                configure({ goal: $event === 'none' ? null : 100 })
              "
            />
            <Input
              v-if="block.goal !== null"
              type="number"
              min="0.01"
              :model-value="block.goal"
              :label="t('PANEL_BLOCKS.GOAL')"
              @update:model-value="configure({ goal: Number($event) })"
            />
            <span class="text-xs text-n-slate-11">{{
              t('PANEL_BLOCKS.FORMAT')
            }}</span>
            <BlockChoices
              :model-value="block.format"
              :options="
                ['auto', 'number', 'currency', 'percent'].map(value => ({
                  value,
                  label: t(`PANEL_BLOCKS.FORMATS.${value}`),
                }))
              "
              grid
              @update:model-value="configure({ format: $event })"
            />
            <Input
              type="number"
              min="0"
              max="4"
              :model-value="block.decimals"
              :label="t('PANEL_BLOCKS.DECIMALS')"
              @update:model-value="configure({ decimals: Number($event) })"
            />
            <Button :label="t('PANEL_BLOCKS.DONE')" @click="advance(null)" />
          </template>
        </div>
      </section>
    </template>
    <Button
      intent="destructive"
      :label="t('PANEL_BLOCKS.REMOVE')"
      @click="emit('remove')"
    />
  </div>
</template>
