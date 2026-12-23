<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useContactOwner } from 'dashboard/composables/useContactOwner';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import PanelSelect from './PanelSelect.vue';
import { PANEL_CONTROL_CLASS } from '../panelStyles';
import BlockFilters from './BlockFilters.vue';
import {
  BLOCK_TYPES,
  BLOCK_COLORS,
  BLOCK_SOURCES,
  needsGroup,
  blockCalculations,
  blockGroups,
  blockDates,
  groupLabel,
  calculationKey as blockCalculationKey,
  cardTypeLabel,
  valueTypeLabel,
  blockUnit,
} from '../panelBlocks';
const props = defineProps({
  widget: { type: Object, required: true },
  catalog: { type: Object, required: true },
  inboxes: { type: Array, required: true },
  openStep: { type: Number, default: null },
  panel: { type: Object, required: true },
  canRemove: { type: Boolean, default: true },
});
const emit = defineEmits(['update:widget', 'update:openStep', 'remove']);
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
const isRatio = computed(
  () =>
    block.value.data_source === 'calculated' &&
    blockUnit(block.value, props.catalog) === 'number' &&
    props.catalog.calculations.find(item => item.id === block.value.calculation)
      ?.expression.operator === 'divide'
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
    }))
);
const groups = computed(() =>
  blockGroups(props.catalog, block.value, contactOwnerEnabled.value)
    .filter(value =>
      ['none', 'inbox', 'agent', block.value.group].includes(value)
    )
    .map(value => ({
      value,
      label: ['none', 'inbox', 'agent'].includes(value)
        ? t(
            `PANEL_BLOCKS.${{ none: 'NO_SPLIT', inbox: 'BY_INBOX', agent: 'BY_AGENT' }[value]}`
          )
        : t('PANEL_BLOCKS.LEGACY_GROUP', {
            group: groupLabel(value, props.catalog, t),
          }),
    }))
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
const chooseSource = source => {
  update({
    block: {
      ...block.value,
      data_source: source,
      calculation: null,
      attribute_id: null,
      operation: null,
      group: null,
      format: 'auto',
    },
    date_basis: source === 'appointments' ? 'appointment_start' : 'event',
    date_attribute: undefined,
  });
};
const chooseCalculation = key => {
  const option = calculations.value.find(item => item.value === key);
  const next = {
    ...block.value,
    calculation: option.calculation || null,
    format: 'auto',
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
    next.group = props.catalog.groups?.includes('none') ? 'none' : null;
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
};
const chooseType = kind => {
  const next = {
    ...props.widget,
    block: { ...block.value, kind },
    size: { number: 'sm', text: 'full' }[kind] || 'md',
  };
  emit('update:widget', next);
};
</script>

<template>
  <div
    class="grid min-w-0 gap-2 [&_label]:!text-[0.8125rem] [&_label]:!leading-4 [&_label]:!font-normal"
    data-testid="block-inspector"
  >
    <h2 class="m-0 text-[0.8125rem] leading-4 font-medium">
      {{ t('PANEL_BLOCKS.CARD') }}
    </h2>
    <Input
      :custom-input-class="PANEL_CONTROL_CLASS"
      size="sm"
      :model-value="widget.title"
      :label="t('PANEL_BLOCKS.CARD_TITLE')"
      @update:model-value="
        update({ title: $event, block: { ...block, auto_title: false } })
      "
    />
    <PanelSelect
      :label="t('PANEL_BLOCKS.CARD_TYPE')"
      :options="
        BLOCK_TYPES.map(type => ({
          value: type.kind,
          icon: type.icon,
          label: cardTypeLabel({ ...block, kind: type.kind }, catalog, t),
        }))
      "
      :model-value="block.kind"
      @update:model-value="chooseType"
    />
    <p v-if="block.kind === 'text'" class="m-0 text-xs text-n-slate-11">
      {{ t('PANEL_BLOCKS.CARD_TEXT_HINT') }}
    </p>
    <template v-else>
      <PanelSelect
        :label="t('PANEL_BLOCKS.STEPS.1')"
        :options="sources"
        :model-value="block.data_source"
        @update:model-value="chooseSource"
      />
      <PanelSelect
        v-if="block.data_source"
        :label="t('PANEL_BLOCKS.STEPS.2')"
        :options="calculations"
        :model-value="calculationKey"
        :search="calculations.length > 6"
        @update:model-value="chooseCalculation"
      />
      <p
        v-if="block.data_source === 'attributes'"
        class="m-0 text-xs text-n-slate-11"
      >
        {{ t('PANEL_BLOCKS.MEASURE_HELP.ATTRIBUTES') }}
      </p>
      <p
        v-else-if="block.data_source === 'contacts'"
        class="m-0 text-xs text-n-slate-11"
      >
        {{ t('PANEL_BLOCKS.MEASURE_HELP.CONTACTS') }}
      </p>
      <p
        v-else-if="block.data_source === 'calculated'"
        class="m-0 text-xs text-n-slate-11"
      >
        {{ t('PANEL_BLOCKS.MEASURE_HELP.CALCULATED') }}
      </p>
      <p v-if="isRatio" class="m-0 text-xs text-n-slate-11">
        {{ t('PANEL_BLOCKS.MEASURE_HELP.RATIO') }}
      </p>
      <p
        v-if="calculationKey"
        class="m-0 text-xs text-n-slate-11"
        data-testid="value-type"
      >
        {{ t('PANEL_BLOCKS.VALUE_TYPE') }}:
        {{ valueTypeLabel(block, catalog, t) }}
      </p>
      <PanelSelect
        v-if="needsGroup(block) && calculationKey"
        :label="t('PANEL_BLOCKS.SPLIT_BY')"
        :options="groups"
        :model-value="block.group"
        @update:model-value="configure({ group: $event })"
      />
      <p
        v-if="needsGroup(block) && calculationKey"
        class="m-0 text-xs text-n-slate-11"
      >
        {{
          block.group === 'agent'
            ? t('PANEL_BLOCKS.AGENT_HINT')
            : t('PANEL_BLOCKS.COMPARE_HINT')
        }}
      </p>
      <section
        v-for="step in [4, 5]"
        :key="step"
        class="border-t border-n-weak pt-2"
      >
        <button
          type="button"
          class="flex min-h-[1.625rem] w-full items-center justify-between gap-2 py-[0.3125rem] text-start text-[0.8125rem] leading-4 hover:text-n-blue-11 focus-visible:outline focus-visible:outline-n-brand [@media(hover:none)]:min-h-11"
          :aria-expanded="openStep === step"
          :aria-controls="`block-step-${step}`"
          @click="advance(openStep === step ? null : step)"
        >
          <span class="min-w-0 flex-1">
            <span class="block">{{
              step === 4
                ? t('PANEL_BLOCKS.FILTER_DATA')
                : t(`PANEL_BLOCKS.STEPS.${step}`)
            }}</span>
            <span v-if="step === 4" class="block text-xs text-n-slate-11">{{
              t(
                widget.filter_scope === 'custom'
                  ? 'PANEL_BLOCKS.OWN_SCOPE'
                  : 'PANEL_BLOCKS.GENERAL_FILTER'
              )
            }}</span>
          </span>
          <Icon
            :icon="
              openStep === step
                ? 'i-lucide-chevron-up'
                : 'i-lucide-chevron-down'
            "
            class="size-4 shrink-0 text-n-slate-11"
          />
        </button>
        <div
          v-if="openStep === step"
          :id="`block-step-${step}`"
          class="grid gap-3 pt-2"
        >
          <template v-if="step === 4">
            <div class="grid gap-2">
              <Button
                v-for="scope in ['panel', 'custom']"
                :key="scope"
                :class="PANEL_CONTROL_CLASS"
                type="button"
                size="sm"
                :intent="
                  widget.filter_scope === scope ? 'primary' : 'secondary'
                "
                :aria-pressed="widget.filter_scope === scope"
                :label="
                  t(
                    scope === 'panel'
                      ? 'PANEL_BLOCKS.PANEL_SCOPE'
                      : 'PANEL_BLOCKS.CHOOSE_OTHER_FILTER'
                  )
                "
                @click="chooseScope(scope)"
              />
            </div>
            <p class="m-0 text-xs text-n-slate-11">
              {{
                t(
                  widget.filter_scope === 'custom'
                    ? 'PANEL_BLOCKS.CARD_SCOPE_HINT'
                    : 'PANEL_BLOCKS.PANEL_FILTER_HINT'
                )
              }}
            </p>
            <BlockFilters
              v-if="widget.filter_scope === 'custom'"
              :model-value="widget"
              :inboxes="inboxes"
              @update:model-value="emit('update:widget', $event)"
            />
            <PanelSelect
              v-if="dates.length > 1"
              :label="t('PANEL_BLOCKS.DATE_BASIS')"
              :model-value="dateKey"
              :options="dates"
              @update:model-value="chooseDate"
            />
          </template>
          <template v-else>
            <span class="text-xs font-medium text-n-slate-11">{{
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
            <PanelSelect
              :label="t('PANEL_BLOCKS.GOAL')"
              :model-value="block.goal === null ? 'none' : 'goal'"
              :options="[
                { value: 'none', label: t('PANEL_BLOCKS.NO_GOAL') },
                { value: 'goal', label: t('PANEL_BLOCKS.WITH_GOAL') },
              ]"
              @update:model-value="
                configure({ goal: $event === 'none' ? null : 100 })
              "
            />
            <Input
              v-if="block.goal !== null"
              :custom-input-class="PANEL_CONTROL_CLASS"
              size="sm"
              type="number"
              min="0.01"
              :model-value="block.goal"
              :label="t('PANEL_BLOCKS.GOAL')"
              @update:model-value="configure({ goal: Number($event) })"
            />
            <PanelSelect
              :label="t('PANEL_BLOCKS.FORMAT')"
              :model-value="block.format"
              :options="
                [
                  'auto',
                  'number',
                  ...(/^[A-Z]{3}$/.test(blockUnit(block, catalog))
                    ? ['currency']
                    : []),
                  'percent',
                ].map(value => ({
                  value,
                  label:
                    value === 'auto'
                      ? t('PANEL_BLOCKS.FORMAT_AUTO', {
                          type: valueTypeLabel(
                            { ...block, format: 'auto' },
                            catalog,
                            t
                          ),
                        })
                      : value === 'currency'
                        ? valueTypeLabel(
                            { ...block, format: 'currency' },
                            catalog,
                            t
                          )
                        : value === 'number'
                          ? t('PANEL_BLOCKS.QUANTITY_FORMAT')
                          : t(`PANEL_BLOCKS.FORMATS.${value}`),
                }))
              "
              @update:model-value="configure({ format: $event })"
            />
            <PanelSelect
              :model-value="block.decimals"
              :label="t('PANEL_BLOCKS.DECIMALS')"
              :options="
                [0, 1, 2, 3, 4].map(value => ({ value, label: String(value) }))
              "
              @update:model-value="configure({ decimals: $event })"
            />
          </template>
        </div>
      </section>
    </template>
    <div class="border-t border-n-weak pt-1.5">
      <Button
        :class="PANEL_CONTROL_CLASS"
        intent="destructive"
        size="sm"
        icon="i-lucide-trash-2"
        :label="t('PANEL_BLOCKS.REMOVE_CARD')"
        :disabled="!canRemove"
        @click="emit('remove')"
      />
    </div>
  </div>
</template>
