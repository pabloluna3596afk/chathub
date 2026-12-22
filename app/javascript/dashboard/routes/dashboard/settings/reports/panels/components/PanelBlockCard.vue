<script setup>
import { computed, ref } from 'vue';
import { useElementSize } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import {
  BLOCK_TYPES,
  BLOCK_COLORS,
  missingStep,
  groupLabel,
  valueTypeLabel,
  periodLabel,
  resultDateRange,
} from '../panelBlocks';
const props = defineProps({
  calculationName: { type: String, default: '' },
  widget: { type: Object, required: true },
  result: { type: Object, default: null },
  loading: { type: Boolean, default: false },
  selected: { type: Boolean, default: false },
  expanded: { type: Boolean, default: false },
  editing: { type: Boolean, default: false },
  catalog: { type: Object, default: () => ({}) },
  error: { type: String, default: '' },
});
defineEmits(['select', 'retry']);
const { t, locale } = useI18n();
const block = computed(() => props.widget.block);
const type = computed(() =>
  BLOCK_TYPES.find(item => item.kind === block.value.kind)
);
const color = computed(() => BLOCK_COLORS[block.value.color]);
const frameClass = computed(() => {
  if (props.selected && props.editing)
    return 'border-2 border-n-brand bg-n-solid-1';
  if (block.value.kind === 'text')
    return props.editing
      ? 'border border-dashed border-n-weak'
      : 'border border-transparent';
  return 'border border-n-weak bg-n-solid-1';
});
const missing = computed(() => missingStep(props.widget));
const state = computed(() => (props.error ? 'error' : props.result?.state));
const points = computed(() => {
  const rows = (props.result?.points || []).map(point => ({
    ...point,
    label:
      block.value.group === 'none'
        ? t('PANEL_BLOCKS.AGGREGATE')
        : (point.label ?? t('PANEL_BLOCKS.UNASSIGNED')),
  }));
  return ['inbox', 'agent'].includes(block.value.group)
    ? rows.sort(
        (left, right) => (right.value ?? -Infinity) - (left.value ?? -Infinity)
      )
    : rows;
});
const max = computed(() =>
  Math.max(1, ...points.value.map(point => Math.abs(point.value)))
);
const total = computed(() =>
  points.value.reduce((sum, point) => sum + point.value, 0)
);
const label = value => {
  if (typeof value === 'boolean')
    return t(`PANEL_BLOCKS.${value ? 'YES' : 'NO'}`);
  if (
    ['day', 'week', 'month'].includes(block.value.group) &&
    /^\d{4}-\d{2}-\d{2}$/.test(value)
  ) {
    return new Intl.DateTimeFormat(locale.value, {
      day: 'numeric',
      month: 'short',
      timeZone: 'UTC',
    }).format(new Date(`${value}T12:00:00Z`));
  }
  if (value === 'Channel::Api') return 'API';
  if (value === 'Channel::Whatsapp') return 'WhatsApp';
  return String(value).startsWith('Channel::')
    ? String(value).replace('Channel::', '')
    : String(value);
};
const formatValue = value => {
  if (value === null || value === undefined)
    return t(
      block.value.data_source === 'calculated'
        ? 'PANEL_CALCULATIONS.NO_BASE'
        : 'PANEL_BLOCKS.NO_DATA'
    );
  const unit = props.result?.unit;
  if (['date', 'datetime'].includes(unit))
    return new Intl.DateTimeFormat(locale.value, {
      dateStyle: 'medium',
      timeZone: props.result?.context?.timezone,
    }).format(new Date(value * 1000));
  const mode = block.value.format;
  const currency =
    ['currency', 'auto'].includes(mode) && /^[A-Z]{3}$/.test(unit);
  const percent = mode === 'percent' || (mode === 'auto' && unit === 'percent');
  return (
    new Intl.NumberFormat(locale.value, {
      maximumFractionDigits: block.value.decimals,
      minimumFractionDigits: block.value.decimals,
      ...(currency
        ? {
            style: 'currency',
            currency: unit,
            currencyDisplay: 'code',
          }
        : {}),
    }).format(value) + (percent ? ' %' : '')
  );
};
const summary = computed(() =>
  t('PANEL_BLOCKS.OVERALL_RESULT', { value: formatValue(props.result?.value) })
);
const valueFrame = ref(null);
const valueProbe = ref(null);
const { width: availableWidth } = useElementSize(valueFrame);
const { width: naturalWidth } = useElementSize(valueProbe);
const valueSize = computed(() => {
  const ratio = naturalWidth.value
    ? availableWidth.value / naturalWidth.value
    : 1;
  if (ratio >= 1) return props.expanded ? 'text-4xl' : 'text-3xl';
  if (ratio >= 0.8) return props.expanded ? 'text-3xl' : 'text-2xl';
  return 'text-xl';
});
const calculationLabel = computed(() => {
  if (block.value.data_source === 'attributes')
    return `${t(`PANEL_BLOCKS.OPERATIONS.${block.value.operation}`)} · ${props.catalog.attributes?.find(field => field.id === block.value.attribute_id)?.label || ''}`;
  if (block.value.data_source === 'calculated') return props.calculationName;
  return t(`PANEL_BLOCKS.CALCULATIONS.${block.value.calculation}`);
});
const recipe = computed(() =>
  [
    t(`PANEL_BLOCKS.SOURCES.${block.value.data_source}`),
    calculationLabel.value,
    ...(block.value.group && !['number', 'meter'].includes(block.value.kind)
      ? [groupLabel(block.value.group, props.catalog, t)]
      : []),
    t(
      props.widget.filter_scope === 'custom'
        ? 'PANEL_BLOCKS.OWN_SCOPE'
        : 'PANEL_BLOCKS.PANEL_FILTER'
    ),
  ].join(' · ')
);
const linePoints = computed(() =>
  points.value
    .map((point, index) =>
      point.value === null
        ? null
        : `${(index * 400) / Math.max(1, points.value.length - 1)},${150 - (point.value / max.value) * 130}`
    )
    .filter(Boolean)
    .join(' ')
);
const segments = computed(() => {
  let offset = 0;
  return points.value
    .filter(point => point.value !== null)
    .map((point, index) => {
      const percentage = total.value
        ? (Math.max(0, point.value) / total.value) * 100
        : 0;
      const segment = {
        ...point,
        percentage,
        offset,
        color: Object.values(BLOCK_COLORS)[index % 4],
      };
      offset -= percentage;
      return segment;
    });
});
const goalPercent = computed(() =>
  block.value.goal
    ? Math.max(0, ((props.result?.value || 0) / block.value.goal) * 100)
    : 0
);
const ownLabel = computed(() =>
  !props.result?.context
    ? t('PANEL_BLOCKS.OWN_SCOPE')
    : t('PANEL_BLOCKS.OWN_FILTER_LABEL', {
        period: periodLabel(
          props.result?.context?.date_preset || props.widget.date_preset,
          t
        ),
        channel:
          Object.entries(props.result?.context?.display_values || {})
            .filter(([key]) => key.endsWith(':inbox_id'))
            .flatMap(([, values]) => values)
            .join(', ') || t('PANEL_BLOCKS.ALL'),
      })
);
</script>

<template>
  <article
    class="panel-block-content flex min-w-0 flex-col gap-3 rounded-xl p-3 text-start focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
    :class="[
      type.span,
      frameClass,
      block.kind === 'text'
        ? 'py-2'
        : block.kind === 'number'
          ? 'min-h-36'
          : 'min-h-64',
      { 'cursor-pointer': editing },
    ]"
    :tabindex="editing ? 0 : undefined"
    :aria-label="widget.title"
    @click="$emit('select')"
    @keydown.enter.self="$emit('select')"
  >
    <h2
      v-if="block.kind === 'text'"
      class="m-0 text-xl font-semibold text-n-slate-12"
    >
      {{ widget.title }}
    </h2>
    <template v-else>
      <div class="flex min-w-0 flex-col gap-2">
        <div class="flex min-w-0 items-start gap-2">
          <Icon
            :icon="type.icon"
            class="mt-0.5 size-4 shrink-0 text-n-slate-11"
          />
          <h3
            class="panel-block-title m-0 min-w-0 flex-1 text-start text-sm font-semibold text-n-slate-12"
          >
            {{ widget.title }}
          </h3>
        </div>
        <span
          v-if="widget.filter_scope === 'custom'"
          class="max-w-full self-start rounded px-1.5 py-0.5 text-xs"
          :class="
            widget.filter_scope === 'custom'
              ? 'bg-n-amber-2 text-n-amber-11'
              : 'bg-n-alpha-2 text-n-slate-11'
          "
          >{{
            widget.filter_scope === 'custom'
              ? ownLabel
              : t('PANEL_BLOCKS.GENERAL_FILTER')
          }}</span
        >
      </div>
      <p
        v-if="result?.context && !loading && widget.filter_scope === 'custom'"
        class="m-0 break-words text-xs text-n-slate-11"
        data-testid="effective-date-range"
      >
        {{ resultDateRange(result.context, locale) }}
      </p>
      <div
        v-if="missing"
        class="flex min-h-24 flex-1 items-center justify-center rounded-lg border border-dashed border-n-strong p-3 text-center text-sm text-n-slate-11"
      >
        {{ t(`PANEL_BLOCKS.MISSING.${missing}`) }}
      </div>
      <div
        v-else-if="loading || (!result && !error)"
        class="flex flex-1 items-center justify-center gap-2 text-sm text-n-slate-11"
        role="status"
      >
        <Spinner />{{ t('PANEL_BLOCKS.LOADING') }}
      </div>
      <div
        v-else-if="
          state === 'forbidden' || result?.error === 'permission_denied'
        "
        class="text-sm text-n-slate-11"
        role="status"
      >
        {{ t('PANEL_BLOCKS.FORBIDDEN') }}
      </div>
      <div
        v-else-if="state === 'error'"
        class="grid justify-items-start gap-2 text-sm text-n-ruby-11"
        role="alert"
      >
        {{ t('PANEL_BLOCKS.CARD_ERROR')
        }}<Button
          intent="secondary"
          size="sm"
          :label="t('PANEL_BLOCKS.RETRY')"
          @click.stop="$emit('retry')"
        />
      </div>
      <p
        v-else-if="state === 'empty' || state === 'no_base'"
        class="my-auto text-center text-sm text-n-slate-11"
      >
        {{
          t(
            state === 'no_base'
              ? 'PANEL_CALCULATIONS.NO_BASE'
              : 'PANEL_BLOCKS.NO_DATA'
          )
        }}
      </p>
      <template v-else>
        <template v-if="block.kind === 'number' || block.kind === 'meter'">
          <div ref="valueFrame" class="relative min-w-0 font-bold tabular-nums">
            <div
              ref="valueProbe"
              aria-hidden="true"
              class="pointer-events-none invisible absolute whitespace-nowrap"
              :class="expanded ? 'text-4xl' : 'text-3xl'"
            >
              {{ formatValue(result.value) }}
            </div>
            <div
              class="break-words [overflow-wrap:anywhere]"
              :class="[color.text, valueSize]"
              data-testid="primary-value"
            >
              {{ formatValue(result.value) }}
            </div>
          </div>
          <template v-if="block.kind === 'number'">
            <span
              v-if="result.trend !== null && result.trend !== undefined"
              class="text-xs"
              :class="result.trend >= 0 ? 'text-n-teal-11' : 'text-n-ruby-11'"
              >{{ result.trend >= 0 ? '▲' : '▼' }}
              {{
                t('PANEL_BLOCKS.TREND', {
                  value: Math.abs(result.trend).toFixed(1),
                })
              }}</span
            >
            <span v-else class="text-xs text-n-slate-11">{{
              t('PANEL_BLOCKS.NO_BASE')
            }}</span>
          </template>
          <template v-if="block.kind === 'meter' && block.goal">
            <span class="text-xs text-n-slate-11">{{
              t('PANEL_BLOCKS.GOAL_PERCENT', { value: Math.round(goalPercent) })
            }}</span>
            <svg
              viewBox="0 0 400 20"
              class="h-5 w-full"
              role="img"
              :aria-label="
                t('PANEL_BLOCKS.GOAL_PERCENT', {
                  value: Math.round(goalPercent),
                })
              "
            >
              <rect
                width="400"
                height="12"
                y="4"
                rx="6"
                class="fill-n-alpha-2"
              />
              <rect
                :width="Math.min(100, goalPercent) * 4"
                height="12"
                y="4"
                rx="6"
                :class="color.fill"
              />
              <path d="M398 0v20" class="stroke-n-slate-12" stroke-width="2" />
            </svg>
          </template>
          <div
            v-if="block.kind === 'meter' && block.goal"
            class="flex justify-between text-xs text-n-slate-11"
          >
            <span>{{ 0 }}</span>
            <span>{{
              t('PANEL_BLOCKS.GOAL_LABEL', { value: formatValue(block.goal) })
            }}</span>
          </div>
          <span v-else-if="block.goal" class="text-xs text-n-slate-11">{{
            t('PANEL_BLOCKS.GOAL_LABEL', { value: formatValue(block.goal) })
          }}</span>
          <span
            v-else-if="block.kind === 'meter'"
            class="text-xs text-n-slate-11"
            >{{ t('PANEL_BLOCKS.SET_GOAL') }}</span
          >
        </template>
        <template v-else>
          <span class="text-xs tabular-nums text-n-slate-11">{{
            summary
          }}</span>
          <svg
            v-if="block.kind === 'line'"
            viewBox="0 0 400 175"
            class="w-full"
            :class="expanded ? 'h-64' : 'h-40'"
            role="img"
            :aria-label="widget.title"
          >
            <path d="M0 155H400M0 80H400" class="stroke-n-weak" fill="none" />
            <polyline
              :points="linePoints"
              fill="none"
              :class="color.stroke"
              stroke-width="3"
              stroke-linejoin="round"
            />
            <text
              v-for="(point, index) in points"
              :key="point.key ?? point.label"
              :x="(index * 360) / Math.max(1, points.length - 1) + 20"
              y="172"
              text-anchor="middle"
              class="fill-n-slate-11 text-sm"
            >
              {{
                points.length <= 8 || index % Math.ceil(points.length / 8) === 0
                  ? label(point.label)
                  : ''
              }}
            </text>
          </svg>
          <ul
            v-else-if="block.kind === 'bars'"
            class="m-0 grid list-none gap-4 p-0 text-sm"
            :aria-label="widget.title"
            data-testid="comparison-bars"
          >
            <li
              v-for="point in points"
              :key="point.key ?? point.label"
              class="grid min-w-0 gap-1.5"
            >
              <div
                class="flex min-w-0 flex-wrap items-baseline justify-between gap-x-3 gap-y-1"
              >
                <span class="min-w-0 flex-1 break-words text-n-slate-12">{{
                  label(point.label)
                }}</span>
                <div
                  class="max-w-full break-words font-medium tabular-nums text-n-slate-12"
                >
                  {{ formatValue(point.value) }}
                </div>
              </div>
              <svg
                v-if="point.value !== null"
                viewBox="0 0 100 6"
                class="h-1.5 w-full"
                aria-hidden="true"
                preserveAspectRatio="none"
              >
                <rect width="100" height="6" rx="3" class="fill-n-alpha-2" />
                <rect
                  :width="(Math.abs(point.value) / max) * 100"
                  height="6"
                  rx="3"
                  :class="color.fill"
                />
              </svg>
            </li>
          </ul>
          <div
            v-else-if="block.kind === 'donut'"
            class="flex flex-wrap items-center gap-4"
          >
            <svg
              viewBox="0 0 42 42"
              class="size-32 shrink-0"
              role="img"
              :aria-label="widget.title"
            >
              <circle
                cx="21"
                cy="21"
                r="15.915"
                fill="none"
                class="stroke-n-weak"
                stroke-width="7"
              />
              <circle
                v-for="segment in segments"
                :key="segment.key ?? segment.label"
                cx="21"
                cy="21"
                r="15.915"
                fill="none"
                :class="segment.color.stroke"
                stroke-width="7"
                :stroke-dasharray="`${segment.percentage} ${100 - segment.percentage}`"
                :stroke-dashoffset="segment.offset"
                transform="rotate(-90 21 21)"
              />
            </svg>
            <ul class="m-0 grid list-none gap-2 p-0 text-xs">
              <li
                v-for="segment in segments"
                :key="segment.key ?? segment.label"
                class="flex items-center gap-2"
              >
                <span
                  class="size-2.5 rounded-sm"
                  :class="segment.color.swatch"
                />{{ label(segment.label)
                }}<b>{{ segment.percentage.toFixed(1) }} %</b>
              </li>
            </ul>
          </div>
          <table v-else class="w-full text-sm">
            <tbody>
              <tr
                v-for="point in points"
                :key="point.key ?? point.label"
                class="border-b border-n-weak"
              >
                <td class="max-w-40 break-words py-2">
                  {{ label(point.label) }}
                </td>
                <td class="w-1/3 px-3">
                  <svg
                    viewBox="0 0 100 6"
                    class="h-1.5 w-full"
                    aria-hidden="true"
                  >
                    <rect
                      width="100"
                      height="6"
                      rx="3"
                      class="fill-n-alpha-2"
                    />
                    <rect
                      :width="(Math.abs(point.value) / max) * 100"
                      height="6"
                      rx="3"
                      :class="color.fill"
                    />
                  </svg>
                </td>
                <td class="text-end font-medium">
                  {{ formatValue(point.value) }}
                </td>
              </tr>
            </tbody>
          </table>
        </template>
      </template>
      <details
        v-if="
          !missing &&
          !loading &&
          result &&
          !['error', 'forbidden'].includes(state)
        "
        class="mt-auto text-xs text-n-slate-11"
      >
        <summary
          class="w-fit cursor-pointer rounded py-1 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
        >
          {{ t('PANEL_WORKSPACE.CARD_DETAIL') }}
        </summary>
        <div class="grid gap-2 border-t border-n-weak pt-2">
          <p
            v-if="result.unit"
            class="m-0 font-medium"
            data-testid="card-value-type"
          >
            {{ valueTypeLabel(block, catalog, t, result.unit) }}
          </p>
          <p class="m-0">{{ recipe }}</p>
          <p
            v-if="result.context && widget.filter_scope !== 'custom'"
            class="m-0"
            data-testid="card-detail-date-range"
          >
            {{ resultDateRange(result.context, locale) }}
          </p>
        </div>
      </details>
    </template>
  </article>
</template>

<style scoped>
.panel-block-title {
  overflow-wrap: normal;
  word-break: normal;
  hyphens: none;
}
.panel-block-content {
  overflow-wrap: anywhere;
}
</style>
