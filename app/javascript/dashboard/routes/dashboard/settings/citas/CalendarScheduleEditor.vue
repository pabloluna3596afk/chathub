<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { CalendarSchedulesAPI } from 'dashboard/api/integrations/calendarBooking';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import DateField from 'dashboard/components-next/date-field/DateField.vue';
import TimeField from 'dashboard/components-next/time-field/TimeField.vue';

const props = defineProps({
  calendars: { type: Array, required: true },
  externalSave: Boolean,
  selectedCalendarId: { type: [String, Number], default: null },
  general: { type: Object, default: null },
  resources: { type: Array, default: () => [] },
});
const emit = defineEmits(['dirty', 'updated', 'general']);
const { t, locale } = useI18n();
const { timezoneLabel, todayKey } = useCalendarTime();
const rows = ref([]);
const saved = ref('');
const error = ref('');
const busy = ref(false);
const DAY_ORDER = [1, 2, 3, 4, 5, 6, 0];
const clock = minute =>
  `${String(Math.floor(minute / 60)).padStart(2, '0')}:${String(minute % 60).padStart(2, '0')}`;
const minutes = value => {
  const [hour, minute] = value.split(':').map(Number);
  return hour * 60 + minute;
};
const dayName = day =>
  new Intl.DateTimeFormat(locale.value, {
    weekday: 'long',
    timeZone: 'UTC',
  }).format(new Date(Date.UTC(2030, 0, 13 + day)));
const closedDateLabel = date =>
  new Intl.DateTimeFormat(locale.value, {
    day: 'numeric',
    month: 'short',
    timeZone: 'UTC',
    ...(date.slice(0, 4) !== todayKey().slice(0, 4) ? { year: 'numeric' } : {}),
  }).format(new Date(`${date}T12:00:00Z`));
const snapshot = () =>
  JSON.stringify(
    rows.value.map(({ id, days, closed_dates, inherits_general }) => ({
      id,
      days,
      closed_dates,
      inherits_general,
    }))
  );
const spansFor = (calendar, day) => {
  if (Object.keys(calendar.weekly_intervals).length)
    return calendar.weekly_intervals[String(day)] || [];
  return calendar.working_days.includes(day)
    ? [[calendar.hour_start * 60, calendar.hour_end * 60]]
    : [];
};
const reset = () => {
  const calendars = props.calendars.filter(item => item.is_enabled);
  const general = props.general || calendars[0];
  rows.value = [
    ...(general
      ? [
          {
            ...general,
            id: 'general',
            summary: t('APPOINTMENTS_SETUP.GENERAL_HOURS'),
          },
        ]
      : []),
    ...calendars,
  ].map(calendar => ({
    ...calendar,
    newClosed: '',
    expanded: calendar.id === 'general',
    inherits_general: Boolean(calendar.inherits_general),
    closed_dates: [...calendar.closed_dates],
    days: DAY_ORDER.map(day => ({
      day,
      spans: spansFor(calendar, day).map(span => span.map(clock)),
    })),
  }));
  saved.value = snapshot();
  error.value = '';
};
const dirty = computed(() => snapshot() !== saved.value);
watch(dirty, value => emit('dirty', value));
watch(
  () => [props.calendars, props.general],
  () => {
    const previous = new Map(rows.value.map(row => [row.id, row]));
    const baseline = new Map(
      JSON.parse(saved.value || '[]').map(row => [row.id, row])
    );
    reset();
    rows.value.forEach(row => {
      const draft = previous.get(row.id);
      if (!draft) return;
      row.expanded = draft.expanded;
      const original = baseline.get(row.id);
      const changed = ['days', 'closed_dates', 'inherits_general'].some(
        key => JSON.stringify(draft[key]) !== JSON.stringify(original[key])
      );
      if (changed) {
        row.days = draft.days;
        row.closed_dates = draft.closed_dates;
        row.inherits_general = draft.inherits_general;
      }
    });
  },
  { immediate: true }
);
watch(
  () => props.selectedCalendarId,
  id => {
    const row = rows.value.find(item => item.id === id);
    if (row) row.expanded = true;
  }
);
const customize = row => {
  if (row.inherits_general) {
    const general = rows.value.find(item => item.id === 'general');
    row.days = JSON.parse(JSON.stringify(general.days));
    row.closed_dates = [...general.closed_dates];
    row.inherits_general = false;
  }
  row.expanded = !row.expanded;
};
const personFor = row =>
  props.resources.find(item => item.calendar_connection_calendar_id === row.id);
const copyDays = (row, source) => {
  row.days
    .filter(day => day !== source && day.spans.length)
    .forEach(day => {
      day.spans = source.spans.map(span => [...span]);
    });
};
const personName = row =>
  props.resources.find(item => item.calendar_connection_calendar_id === row.id)
    ?.name || row.summary;
const addBreak = day => {
  const span = day.spans.at(-1);
  const end = span[1];
  const middle = Math.floor((minutes(span[0]) + minutes(end)) / 120) * 60;
  if (middle <= minutes(span[0]) || middle + 60 >= minutes(end)) return;
  span[1] = clock(middle);
  day.spans.push([clock(middle + 60), end]);
};
const save = async () => {
  busy.value = true;
  error.value = '';
  try {
    await rows.value.reduce(async (previous, row) => {
      await previous;
      return CalendarSchedulesAPI.update(
        row.id,
        row.inherits_general
          ? { inherit_general: true }
          : {
              ...(row.id === 'general' ? {} : { inherit_general: false }),
              weekly_intervals: Object.fromEntries(
                row.days.map(day => [
                  String(day.day),
                  day.spans.map(span => span.map(minutes)),
                ])
              ),
              closed_dates: row.closed_dates,
            }
      );
    }, Promise.resolve());
    saved.value = snapshot();
    emit('updated');
    return true;
  } catch {
    error.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
    return false;
  } finally {
    busy.value = false;
  }
};
defineExpose({ save, discard: reset });
</script>

<template>
  <div class="flex min-w-0 flex-col gap-3">
    <p class="m-0 text-xs text-n-slate-11">
      {{ timezoneLabel }}
    </p>
    <p
      v-if="error && !externalSave"
      role="alert"
      class="m-0 text-body-main text-n-ruby-11"
    >
      {{ error }}
    </p>
    <p v-if="!rows.length" class="m-0 text-body-main text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.NO_CALENDAR') }}
    </p>
    <section
      v-for="row in rows"
      v-show="selectedCalendarId === null || selectedCalendarId === row.id"
      :key="row.id"
      class="flex min-w-0 flex-col gap-3"
    >
      <div class="flex items-center justify-between gap-3">
        <div class="flex min-w-0 items-center gap-2 text-body-main">
          <span
            v-if="personFor(row)?.kind === 'place'"
            class="i-lucide-building-2 size-5 shrink-0 text-n-slate-11"
            aria-hidden="true"
          />
          <Avatar
            v-else-if="row.id !== 'general'"
            :name="personName(row)"
            :src="personFor(row)?.thumbnail || ''"
            :size="24"
            rounded-full
          />
          <div class="min-w-0">
            <h3 class="break-words font-medium text-n-slate-12">
              {{ row.id === 'general' ? row.summary : personName(row) }}
            </h3>
            <p v-if="row.id !== 'general'" class="m-0 text-n-slate-11">
              {{
                $t(
                  row.inherits_general
                    ? 'APPOINTMENTS_SETUP.INHERIT_HOURS'
                    : 'APPOINTMENTS_SETUP.OWN_HOURS'
                )
              }}
            </p>
          </div>
        </div>
        <Button
          v-if="row.id !== 'general'"
          type="button"
          intent="tertiary"
          :label="$t('APPOINTMENTS_SETUP.CHANGE')"
          :aria-expanded="row.expanded"
          @click="customize(row)"
        />
      </div>
      <Button
        v-if="row.inherits_general"
        type="button"
        intent="link"
        class="self-start"
        :label="$t('APPOINTMENTS_SETUP.GENERAL_HOURS')"
        @click="emit('general')"
      />
      <template v-if="row.expanded && !row.inherits_general">
        <Button
          v-if="row.id !== 'general'"
          type="button"
          intent="link"
          class="self-start"
          :label="$t('APPOINTMENTS_SETUP.USE_GENERAL')"
          @click="
            row.inherits_general = true;
            row.expanded = false;
          "
        />
        <div
          v-for="day in row.days"
          :key="day.day"
          class="flex min-w-0 flex-wrap items-center gap-3 sm:flex-nowrap"
        >
          <label
            class="flex min-h-8 w-28 shrink-0 items-center gap-2 text-body-main text-n-slate-12"
            ><Checkbox
              :model-value="Boolean(day.spans.length)"
              :disabled="busy"
              @update:model-value="
                day.spans = $event ? [['08:00', '18:00']] : []
              "
            />{{ dayName(day.day) }}</label
          >
          <span
            v-if="!day.spans.length"
            class="text-body-main text-n-slate-11"
            >{{ $t('APPOINTMENTS_SETUP.CLOSED_DAY') }}</span
          >
          <div v-else class="flex min-w-0 flex-wrap items-center gap-2">
            <div
              v-for="(span, index) in day.spans"
              :key="index"
              class="flex items-center gap-2"
            >
              <TimeField
                v-model="span[0]"
                class="w-28"
                :disabled="busy"
                :aria-label="`${dayName(day.day)} · ${$t('APPOINTMENTS_SETUP.START')}`"
              />
              <span class="text-n-slate-11" aria-hidden="true">–</span>
              <TimeField
                v-model="span[1]"
                class="w-28"
                :disabled="busy"
                :aria-label="`${dayName(day.day)} · ${$t('APPOINTMENTS_SETUP.END')}`"
              />
              <Button
                v-if="day.spans.length > 1"
                type="button"
                intent="tertiary"
                icon="i-lucide-x"
                :aria-label="$t('APPOINTMENTS_SETUP.REMOVE')"
                @click="day.spans.splice(index, 1)"
              />
            </div>
            <Button
              type="button"
              intent="tertiary"
              :label="$t('APPOINTMENTS_SETUP.BREAK')"
              @click="addBreak(day)"
            />
            <Button
              v-if="day === row.days.find(item => item.spans.length)"
              type="button"
              intent="link"
              class="self-start"
              :label="$t('APPOINTMENTS_SETUP.COPY_DAYS')"
              :disabled="busy"
              @click="copyDays(row, day)"
            />
          </div>
        </div>
        <label class="flex flex-col gap-1.5 text-body-main text-n-slate-11"
          ><span>{{ $t('APPOINTMENTS_SETUP.CLOSED') }}</span
          ><span class="flex items-center gap-2"
            ><DateField
              v-model="row.newClosed"
              compact
              class="w-40 min-w-0" /><Button
              type="button"
              intent="secondary"
              icon="i-lucide-plus"
              :aria-label="$t('APPOINTMENTS_SETUP.ADD')"
              :disabled="
                !row.newClosed || row.closed_dates.includes(row.newClosed)
              "
              @click="
                row.closed_dates.push(row.newClosed);
                row.newClosed = '';
              " /></span
        ></label>
        <div class="flex flex-wrap gap-2">
          <Button
            v-for="date in row.closed_dates"
            :key="date"
            type="button"
            intent="secondary"
            :label="closedDateLabel(date)"
            icon="i-lucide-x"
            :aria-label="`${$t('APPOINTMENTS_SETUP.REMOVE')} ${date}`"
            @click="
              row.closed_dates = row.closed_dates.filter(item => item !== date)
            "
          />
        </div>
      </template>
    </section>
  </div>
</template>
