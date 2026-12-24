<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ChannelIcon from 'dashboard/components-next/icon/ChannelIcon.vue';
import { CHANNEL_NAME_KEYS, INBOX_TYPES } from 'dashboard/helper/inbox';
import OverlayScrollArea from 'dashboard/components-next/OverlayScrollArea.vue';
import {
  BLOCK_COLORS,
  missingStep,
  valueTypeLabel,
  periodLabel,
  resultDateRange,
} from '../panelBlocks';
const props = defineProps({
  calculationName: { type: String, default: '' },
  widget: { type: Object, required: true },
  result: { type: Object, default: null },
  loading: Boolean,
  expanded: Boolean,
  catalog: { type: Object, default: () => ({}) },
  error: { type: String, default: '' },
  period: { type: String, default: 'last_7_days' },
});
defineEmits(['retry']);
const { t, locale } = useI18n();
const block = computed(() => props.widget.block);
const color = computed(() => BLOCK_COLORS[block.value.color]);
const missing = computed(() => missingStep(props.widget));
const state = computed(() => (props.error ? 'error' : props.result?.state));
// Beyond this the default three-row card would cut the last bar.
const BARS_ROOMY_ROWS = 6;
const points = computed(() => {
  const rows = [...(props.result?.points || [])].map(point => ({
    ...point,
    label: point.label ?? t('PANEL_BLOCKS.UNASSIGNED'),
  }));
  if (['inbox', 'agent', 'channel'].includes(block.value.group))
    rows.sort(
      (left, right) => (right.value ?? -Infinity) - (left.value ?? -Infinity)
    );
  return rows;
});
const hasValue = computed(
  () => props.result?.value !== null && props.result?.value !== undefined
);
const readableValue = computed(
  () =>
    hasValue.value &&
    !props.loading &&
    !props.error &&
    !missing.value &&
    !['error', 'forbidden', 'no_base'].includes(state.value) &&
    props.result?.error !== 'permission_denied'
);
const ownLabel = computed(() =>
  !props.result?.context
    ? t('PANEL_BLOCKS.OWN_SCOPE')
    : t('PANEL_BLOCKS.OWN_FILTER_LABEL', {
        period: periodLabel(
          props.result.context.date_preset || props.period,
          t
        ),
        channel:
          Object.entries(props.result.context.display_values || {})
            .filter(([key]) => key.endsWith(':inbox_id'))
            .flatMap(([, values]) => values)
            .join(', ') || t('PANEL_BLOCKS.ALL'),
      })
);
const max = computed(() =>
  Math.max(1, ...points.value.map(point => Math.abs(point.value || 0)))
);
const total = computed(() =>
  points.value.reduce((sum, point) => sum + Math.max(0, point.value || 0), 0)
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
  return CHANNEL_NAME_KEYS[value]
    ? t(`INBOX_MGMT.CHANNELS.${CHANNEL_NAME_KEYS[value]}`)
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

const comparison = computed(() => props.result?.difference);
const comparisonColor = computed(() => {
  const direction = [
    'resolved_count',
    'resolved_percent',
    'confirmed_count',
    'confirmed_percent',
  ].includes(block.value.calculation)
    ? 1
    : 0;
  if (!direction || !comparison.value)
    return 'text-crm-menu-muted dark:text-crm-menu-muted-dark';
  return comparison.value * direction > 0 ? 'text-n-teal-11' : 'text-n-ruby-11';
});
const comparisonPeriod = computed(
  () => props.result?.context?.date_preset || props.period
);
const comparisonDirection = computed(() =>
  comparison.value < 0 ? 'less' : 'more'
);
const comparisonValue = computed(() => {
  if (comparison.value === null || comparison.value === undefined) return '';
  const value = Math.abs(comparison.value);
  let formatted = formatValue(value);
  if (['date', 'datetime'].includes(props.result?.unit)) {
    formatted = new Intl.NumberFormat(locale.value).format(value);
  } else if (props.result?.unit === 'percent') {
    formatted = t(
      value === 1
        ? 'PANEL_SIMPLE.PERCENTAGE_POINT'
        : 'PANEL_SIMPLE.PERCENTAGE_POINTS',
      {
        value: new Intl.NumberFormat(locale.value, {
          maximumFractionDigits: Math.max(1, block.value.decimals),
        }).format(value),
      }
    );
  }
  return formatted;
});
const series = computed(() => props.result?.series || []);
const sparkline = computed(() => {
  const values = series.value
    .map(point => point.value)
    .filter(value => value !== null);
  if (!values.length) return props.result?.value === 0 ? ['0,30 240,30'] : [];
  const low = Math.min(...values);
  const range = Math.max(1, Math.max(...values) - low);
  const segments = [];
  let current = [];
  series.value.forEach((point, index) => {
    if (point.value === null) {
      if (current.length) segments.push(current.join(' '));
      current = [];
      return;
    }
    current.push(
      `${(index * 240) / Math.max(1, series.value.length - 1)},${34 - ((point.value - low) / range) * 28}`
    );
  });
  if (current.length) segments.push(current.join(' '));
  if (series.value.length === 1) return [`0,20 240,20`];
  return segments;
});
const lines = computed(() => {
  const range = Math.max(
    1,
    ...points.value.map(point => Math.abs(point.value || 0))
  );
  const segments = [[]];
  points.value.forEach((point, index) => {
    if (point.value === null) {
      segments.push([]);
      return;
    }
    segments
      .at(-1)
      .push(
        `${(index * 400) / Math.max(1, points.value.length - 1)},${155 - (point.value / range) * 140}`
      );
  });
  // A lone point is repeated so that its round cap is drawn.
  return segments
    .filter(segment => segment.length)
    .map(segment =>
      (segment.length > 1 ? segment : [...segment, ...segment]).join(' ')
    );
});
const barMin = computed(() =>
  Math.min(0, ...points.value.map(point => point.value || 0))
);
const barMax = computed(() =>
  Math.max(1, ...points.value.map(point => point.value || 0))
);
const barY = value =>
  ((barMax.value - value) / (barMax.value - barMin.value)) * 100;
const barStep = computed(() => 100 / Math.max(1, points.value.length));
// Each bar is centred in its date; with few dates it stays a bar, not a block.
const MAX_BAR_WIDTH = 8;
const barWidth = computed(() => Math.min(MAX_BAR_WIDTH, barStep.value * 0.84));
const goalPercent = computed(() =>
  block.value.goal
    ? Math.max(
        0,
        Math.min(100, ((props.result?.value || 0) / block.value.goal) * 100)
      )
    : 0
);
// After four colours the palette repeats in a softer tone.
const DONUT_TONES = ['', 'opacity-60', 'opacity-30'];
const donut = computed(() => {
  let offset = 0;
  return points.value.map((point, index) => {
    const percentage = total.value
      ? (Math.max(0, point.value || 0) / total.value) * 100
      : 0;
    const item = {
      ...point,
      percentage,
      offset,
      color: Object.values(BLOCK_COLORS)[index % 4],
      tone: DONUT_TONES[Math.floor(index / 4) % DONUT_TONES.length],
    };
    offset -= percentage;
    return item;
  });
});
// Gmail and Outlook arrive as their own groups: both are email inboxes.
const EMAIL_PROVIDERS = { Gmail: 'google', Outlook: 'microsoft' };
const channelInbox = value => ({
  channel_type: EMAIL_PROVIDERS[value] ? INBOX_TYPES.EMAIL : value,
  provider: EMAIL_PROVIDERS[value],
});
</script>

<template>
  <article
    class="flex h-full min-h-0 min-w-0 flex-col px-3.5 pb-3 pt-[0.8125rem] text-start text-crm-menu-strong dark:text-crm-menu-strong-dark"
    :aria-label="widget.title"
    :aria-description="calculationName"
  >
    <h3
      class="m-0 mb-1 min-w-0 pe-6 text-[0.8125rem] font-medium leading-[1.125rem] text-crm-menu-text dark:text-crm-menu-text-dark"
    >
      {{ widget.title }}
    </h3>
    <p
      v-if="widget.filter_scope === 'custom'"
      class="m-0 mb-1 text-[0.6875rem] text-crm-menu-muted dark:text-crm-menu-muted-dark"
    >
      {{ ownLabel }}
    </p>
    <span v-if="readableValue" class="sr-only" data-testid="card-value-type">{{
      valueTypeLabel(block, catalog, t, result.unit)
    }}</span>
    <span
      v-if="readableValue && !['number', 'meter'].includes(block.kind)"
      class="sr-only"
      >{{
        t('PANEL_BLOCKS.OVERALL_RESULT', { value: formatValue(result.value) })
      }}</span
    >
    <span
      v-if="widget.filter_scope === 'custom' && result?.context"
      class="sr-only"
      data-testid="effective-date-range"
      >{{ resultDateRange(result.context, locale) }}</span
    >
    <div
      v-if="missing"
      class="my-auto text-xs text-crm-menu-muted dark:text-crm-menu-muted-dark"
    >
      {{ t(`PANEL_BLOCKS.MISSING.${missing}`) }}
    </div>
    <div
      v-else-if="block.kind !== 'text' && (loading || (!result && !error))"
      class="flex flex-1 items-center justify-center gap-2 text-xs text-crm-menu-muted dark:text-crm-menu-muted-dark"
      role="status"
    >
      <Spinner />{{ t('PANEL_BLOCKS.LOADING') }}
    </div>
    <p
      v-else-if="state === 'forbidden' || result?.error === 'permission_denied'"
      class="my-auto text-xs text-crm-menu-muted dark:text-crm-menu-muted-dark"
      role="status"
    >
      {{ t('PANEL_BLOCKS.FORBIDDEN') }}
    </p>
    <div
      v-else-if="state === 'error'"
      class="my-auto grid justify-items-start gap-2 text-xs text-n-ruby-11"
      role="alert"
    >
      {{
        t(
          result?.error === 'too_many_records'
            ? 'PANEL_WORKSPACE.TOO_MANY_RECORDS'
            : 'PANEL_BLOCKS.CARD_ERROR'
        )
      }}<Button
        intent="secondary"
        size="sm"
        :label="t('PANEL_BLOCKS.RETRY')"
        @click.stop="$emit('retry')"
      />
    </div>
    <template v-else-if="block.kind === 'text'" />
    <p
      v-else-if="
        state === 'no_base' ||
        (state === 'empty' &&
          (!hasValue || !['number', 'meter'].includes(block.kind)))
      "
      class="my-auto text-xs text-crm-menu-muted dark:text-crm-menu-muted-dark"
    >
      {{
        t(
          state === 'no_base'
            ? 'PANEL_CALCULATIONS.NO_BASE'
            : 'PANEL_BLOCKS.NO_DATA'
        )
      }}
    </p>
    <template v-else-if="block.kind === 'number' || block.kind === 'meter'">
      <div
        class="break-words text-[1.6875rem] font-semibold leading-8 tracking-tight tabular-nums"
        :class="
          (expanded || widget.layout?.height > 2) &&
          'md:text-[2.125rem] md:leading-10'
        "
        data-testid="primary-value"
      >
        {{ formatValue(result.value) }}
      </div>

      <p
        class="mb-0 mt-0.5 text-xs leading-4"
        :class="comparisonColor"
        data-testid="period-comparison"
      >
        <template v-if="comparison === 0">
          {{ t('PANEL_SIMPLE.UNCHANGED') }}
        </template>
        <template v-else-if="comparisonValue">
          {{ comparisonValue }}
          {{ t(`PANEL_SIMPLE.DIRECTION.${comparisonDirection}`) }}
          <span
            class="font-normal text-crm-menu-muted dark:text-crm-menu-muted-dark"
            >{{
              t(
                `PANEL_SIMPLE.${result.unit === 'percent' ? 'COMPACT_COMPARE' : 'COMPARE'}.${comparisonPeriod}`
              )
            }}</span
          >
        </template>
        <template v-else>{{ t('PANEL_BLOCKS.NO_BASE') }}</template>
      </p>
      <svg
        v-if="block.kind === 'meter' && block.goal"
        viewBox="0 0 240 12"
        class="mt-auto h-5 w-full"
        role="img"
        :aria-label="
          t('PANEL_BLOCKS.GOAL_PERCENT', { value: Math.round(goalPercent) })
        "
      >
        <rect width="240" height="8" y="2" rx="4" class="fill-n-alpha-2" />
        <rect
          :width="goalPercent * 2.4"
          height="8"
          y="2"
          rx="4"
          :class="color.fill"
        />
      </svg>
      <svg
        v-else-if="sparkline.length"
        viewBox="0 0 240 40"
        preserveAspectRatio="none"
        class="mt-auto h-[2.125rem] min-h-0 w-full flex-1 pt-1"
        :class="comparisonColor"
        role="img"
        :aria-label="t('PANEL_SIMPLE.EVOLUTION')"
      >
        <polyline
          v-for="(segment, index) in sparkline"
          :key="index"
          :points="segment"
          fill="none"
          stroke="currentColor"
          stroke-width="1.8"
          vector-effect="non-scaling-stroke"
          stroke-linecap="round"
          stroke-linejoin="round"
        />
      </svg>
    </template>
    <div
      v-else-if="
        block.kind === 'bars' && ['day', 'week', 'month'].includes(block.group)
      "
      class="flex min-h-0 flex-1 flex-col gap-1 pt-2"
    >
      <svg class="min-h-0 w-full flex-1" role="img" :aria-label="widget.title">
        <g v-for="(point, index) in points" :key="point.key">
          <title>
            {{ label(point.label) }}: {{ formatValue(point.value) }}
          </title>
          <rect
            v-if="point.value !== null"
            :x="`${index * barStep + (barStep - barWidth) / 2}%`"
            :y="`${Math.min(barY(point.value || 0), barY(0))}%`"
            :width="`${barWidth}%`"
            :height="`${Math.abs(barY(point.value || 0) - barY(0))}%`"
            rx="4"
            class="opacity-20 hover:opacity-100"
            :class="color.fill"
          />
        </g>
      </svg>
      <div
        class="flex text-[0.6875rem] text-crm-menu-muted dark:text-crm-menu-muted-dark"
      >
        <span
          v-for="(point, index) in points"
          :key="point.key"
          class="min-w-0 flex-1 text-center whitespace-nowrap"
        >
          {{
            index % Math.max(1, Math.ceil(points.length / 8)) === 0
              ? label(point.label)
              : ''
          }}
        </span>
      </div>
    </div>
    <svg
      v-else-if="block.kind === 'line'"
      viewBox="0 0 400 180"
      preserveAspectRatio="none"
      class="min-h-0 w-full flex-1 pt-2"
      role="img"
      :aria-label="widget.title"
    >
      <polyline
        v-for="(segment, index) in lines"
        :key="index"
        :points="segment"
        fill="none"
        :class="color.stroke"
        stroke-width="2"
        stroke-linecap="round"
        stroke-linejoin="round"
        vector-effect="non-scaling-stroke"
      />
    </svg>
    <div
      v-else-if="block.kind === 'donut'"
      class="flex min-h-0 flex-1 items-center gap-3"
    >
      <svg
        viewBox="0 0 44 44"
        class="h-full min-h-0 w-1/2"
        role="img"
        :aria-label="widget.title"
      >
        <circle
          cx="22"
          cy="22"
          r="16"
          fill="none"
          stroke-width="6"
          class="stroke-n-alpha-2"
        />
        <circle
          v-for="segment in donut"
          :key="segment.key"
          cx="22"
          cy="22"
          r="16"
          fill="none"
          stroke-width="6"
          :stroke-dasharray="`${segment.percentage} ${100 - segment.percentage}`"
          :stroke-dashoffset="segment.offset"
          pathLength="100"
          :class="[segment.color.stroke, segment.tone]"
          transform="rotate(-90 22 22)"
        />
      </svg>
      <ul class="m-0 min-w-0 flex-1 list-none p-0 text-xs">
        <li
          v-for="segment in donut"
          :key="segment.key"
          class="flex items-center gap-2 py-0.5"
        >
          <span
            data-testid="donut-swatch"
            class="size-2 shrink-0 rounded-full"
            :class="[segment.color.swatch, segment.tone]"
            aria-hidden="true"
          />
          <span class="min-w-0 flex-1 truncate">{{ label(segment.label) }}</span
          ><span>{{ formatValue(segment.value) }}</span>
        </li>
      </ul>
    </div>
    <OverlayScrollArea
      v-else
      class="min-h-0 flex-1"
      :class="
        block.kind === 'table' && !widget.layout?.height && 'max-h-[10rem]'
      "
      :data-testid="block.kind === 'bars' ? 'comparison-bars' : 'panel-list'"
    >
      <div
        class="grid min-h-full grid-cols-[fit-content(65%)_minmax(2rem,1fr)_auto] content-center gap-x-2.5 pt-1.5"
        :class="
          block.kind === 'bars' && points.length > BARS_ROOMY_ROWS
            ? 'gap-y-1.5'
            : 'gap-y-[0.6875rem]'
        "
      >
        <div
          v-for="point in points"
          :key="point.key"
          data-testid="panel-list-row"
          class="col-span-3 grid grid-cols-subgrid items-center text-xs"
        >
          <span class="flex min-w-0 items-center gap-1.5"
            ><ChannelIcon
              v-if="block.group === 'channel' && point.key !== 'null'"
              :inbox="channelInbox(point.label)"
              variant="colored-line"
              class="size-[0.9375rem] shrink-0"
            /><span data-list-label class="truncate">{{
              label(point.label)
            }}</span></span
          >
          <svg
            v-if="point.value !== null"
            width="100%"
            height="7"
            class="h-[0.4375rem] w-full"
            aria-hidden="true"
          >
            <rect width="100%" height="7" rx="3.5" class="fill-n-alpha-2" />
            <rect
              :width="`${(Math.abs(point.value || 0) / max) * 100}%`"
              height="7"
              rx="3.5"
              :class="color.fill"
            />
          </svg>
          <span v-if="point.value === null" aria-hidden="true" />
          <span class="text-end font-medium tabular-nums">{{
            formatValue(point.value)
          }}</span>
        </div>
      </div>
    </OverlayScrollArea>
  </article>
</template>
