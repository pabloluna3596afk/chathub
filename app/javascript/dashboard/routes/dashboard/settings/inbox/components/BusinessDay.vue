<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import parse from 'date-fns/parse';
import differenceInMinutes from 'date-fns/differenceInMinutes';
import { generateTimeSlots } from '../helpers/businessHour';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import NextSelect from 'dashboard/components-next/select/Select.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import TimeField from 'dashboard/components-next/time-field/TimeField.vue';
import Button from 'dashboard/components-next/button/Button.vue';
const props = defineProps({
  dayName: { type: String, required: true },
  timeSlot: { type: Object, default: () => ({ from: '', to: '' }) },
  intervals: { type: Array, default: null },
  disabled: Boolean,
  copyable: Boolean,
});
const emit = defineEmits(['update', 'update:intervals', 'copy']);
const { t } = useI18n();
const timeSlots = generateTimeSlots(30);
const groupByPeriod = slots =>
  ['AM', 'PM']
    .map(period => ({
      label: period,
      options: slots
        .filter(slot => slot.endsWith(period))
        .map(slot => ({ value: slot, label: slot })),
    }))
    .filter(group => group.options.length);
const dayLabel = computed(() =>
  t(`DAYS_OF_WEEK.${props.dayName.toUpperCase()}`)
);
const fromTimeSlots = computed(() => groupByPeriod(timeSlots));
const toTimeSlots = computed(() =>
  groupByPeriod(timeSlots.filter(slot => slot !== '12:00 AM'))
);
const update = attributes =>
  emit('update', { ...props.timeSlot, ...attributes });
const isDayEnabled = computed({
  get: () => Boolean(props.timeSlot.from && props.timeSlot.to),
  set: value =>
    update({
      from: value ? timeSlots[0] : '',
      to: value ? timeSlots[16] : '',
      valid: value,
      openAllDay: false,
    }),
});
const fromDate = computed(() =>
  parse(props.timeSlot.from, 'hh:mm a', new Date())
);
const toDate = computed(() => parse(props.timeSlot.to, 'hh:mm a', new Date()));
const fromTime = computed({
  get: () => props.timeSlot.from,
  set: value =>
    update({
      from: value,
      valid:
        differenceInMinutes(toDate.value, parse(value, 'hh:mm a', new Date())) >
        0,
    }),
});
const toTime = computed({
  get: () => props.timeSlot.to,
  set: value =>
    update({
      to: value,
      valid:
        value === '12:00 AM' ||
        differenceInMinutes(
          parse(value, 'hh:mm a', new Date()),
          fromDate.value
        ) > 0,
    }),
});
const isOpenAllDay = computed({
  get: () => props.timeSlot.openAllDay,
  set: value =>
    update({
      from: value ? '12:00 AM' : '09:00 AM',
      to: value ? '11:59 PM' : '05:00 PM',
      valid: true,
      openAllDay: value,
    }),
});
const totalHours = computed(() => {
  if (props.timeSlot.openAllDay) return '24h';
  const total = differenceInMinutes(toDate.value, fromDate.value);
  const [hours, minutes] = [Math.floor(total / 60), total % 60];
  return (
    [hours && `${hours}h`, minutes && `${minutes}m`]
      .filter(Boolean)
      .join(' ') || '0m'
  );
});
const hasError = computed(() => !props.timeSlot.valid);
const changeInterval = (index, side, value) =>
  emit(
    'update:intervals',
    props.intervals.map((span, position) =>
      position === index
        ? span.map((time, edge) => (edge === side ? value : time))
        : [...span]
    )
  );
const minutesOf = value => {
  const [hour, minute] = value.split(':').map(Number);
  return hour * 60 + minute;
};
const clock = minute =>
  `${String(Math.floor(minute / 60)).padStart(2, '0')}:${String(minute % 60).padStart(2, '0')}`;
const addBreak = () => {
  const spans = props.intervals.map(span => [...span]);
  const last = spans.at(-1);
  const end = last[1];
  const middle = Math.floor((minutesOf(last[0]) + minutesOf(end)) / 120) * 60;
  if (middle <= minutesOf(last[0]) || middle + 60 >= minutesOf(end)) return;
  last[1] = clock(middle);
  spans.push([clock(middle + 60), end]);
  emit('update:intervals', spans);
};
</script>

<template>
  <tr
    v-if="intervals !== null"
    class="grid grid-cols-1 gap-1 py-1.5 lg:table-row"
  >
    <td class="block align-top lg:table-cell lg:w-32 lg:py-1 lg:pe-3">
      <label
        class="m-0 flex min-h-8 items-center gap-2 text-body-main text-n-slate-12"
      >
        <Checkbox
          :model-value="Boolean(intervals.length)"
          :disabled="disabled"
          @update:model-value="
            emit('update:intervals', $event ? [['08:00', '18:00']] : [])
          "
        />{{ dayLabel }}
      </label>
    </td>
    <td class="block lg:table-cell lg:py-1">
      <span v-if="!intervals.length" class="text-body-main text-n-slate-11">{{
        $t('APPOINTMENTS_SETUP.CLOSED_DAY')
      }}</span>
      <div v-else class="flex min-w-0 flex-wrap items-center gap-2">
        <div
          v-for="(span, index) in intervals"
          :key="index"
          class="flex items-center gap-2"
        >
          <TimeField
            :model-value="span[0]"
            class="w-24 sm:w-28"
            :disabled="disabled"
            :aria-label="`${dayLabel}: ${$t('APPOINTMENTS_SETUP.START')}`"
            @update:model-value="changeInterval(index, 0, $event)"
          />
          <span class="text-n-slate-11" aria-hidden="true">–</span>
          <TimeField
            :model-value="span[1]"
            class="w-24 sm:w-28"
            :disabled="disabled"
            :aria-label="`${dayLabel}: ${$t('APPOINTMENTS_SETUP.END')}`"
            @update:model-value="changeInterval(index, 1, $event)"
          />
          <Button
            v-if="intervals.length > 1"
            type="button"
            intent="tertiary"
            icon="i-lucide-x"
            :disabled="disabled"
            :aria-label="$t('APPOINTMENTS_SETUP.REMOVE')"
            @click="
              emit(
                'update:intervals',
                intervals.filter((item, position) => position !== index)
              )
            "
          />
        </div>
        <Button
          type="button"
          intent="tertiary"
          :disabled="disabled"
          :label="$t('APPOINTMENTS_SETUP.BREAK')"
          @click="addBreak"
        />
        <Button
          v-if="copyable"
          type="button"
          intent="link"
          :disabled="disabled"
          :label="$t('APPOINTMENTS_SETUP.COPY_DAYS')"
          @click="emit('copy')"
        />
      </div>
    </td>
  </tr>

  <tr v-else class="grid grid-cols-1 gap-1 px-3 py-1.5 lg:table-row lg:p-0">
    <td class="block lg:table-cell lg:py-1 lg:ps-4 lg:pe-3">
      <label class="m-0 flex min-h-8 items-center gap-2">
        <Checkbox v-model="isDayEnabled" name="enable-day" class="shrink-0" />
        <span class="text-body-main text-n-slate-12 font-medium">
          {{ dayLabel }}
        </span>
      </label>
    </td>
    <td class="block lg:table-cell lg:py-1 lg:pe-3">
      <div v-if="isDayEnabled" class="flex flex-col gap-1.5">
        <div class="flex min-w-0 flex-wrap items-center gap-2 lg:flex-nowrap">
          <label
            class="m-0 flex min-h-8 basis-full items-center gap-2 lg:basis-auto"
          >
            <Checkbox
              v-model="isOpenAllDay"
              name="enable-open-all-day"
              class="shrink-0"
            />
            <span class="text-body-main text-n-slate-12">{{
              $t('INBOX_MGMT.BUSINESS_HOURS.ALL_DAY')
            }}</span>
          </label>
          <NextSelect
            v-model="fromTime"
            :groups="fromTimeSlots"
            :placeholder="$t('INBOX_MGMT.BUSINESS_HOURS.DAY.CHOOSE')"
            :disabled="isOpenAllDay"
            full-width
            class="min-w-0 flex-1 lg:max-w-36 [&_select]:!h-8 [&_select]:!min-w-0 [&_select]:!text-[0.8125rem]"
            :aria-label="`${dayLabel}: ${$t('SIDEBAR.CALENDAR_PAGE.MODAL.START_TIME')}`"
          />
          <div class="flex items-center">
            <Icon icon="i-lucide-minus size-4" />
          </div>
          <NextSelect
            v-model="toTime"
            :groups="toTimeSlots"
            :placeholder="$t('INBOX_MGMT.BUSINESS_HOURS.DAY.CHOOSE')"
            :disabled="isOpenAllDay"
            full-width
            class="min-w-0 flex-1 lg:max-w-36 [&_select]:!h-8 [&_select]:!min-w-0 [&_select]:!text-[0.8125rem]"
            :aria-label="`${dayLabel}: ${$t('SIDEBAR.CALENDAR_PAGE.MODAL.END_TIME')}`"
          />
        </div>
        <span v-if="hasError" class="error text-label-small text-n-ruby-9">
          {{ $t('INBOX_MGMT.BUSINESS_HOURS.DAY.VALIDATION_ERROR') }}
        </span>
      </div>
      <span v-else class="text-body-main text-n-slate-11">
        {{ $t('INBOX_MGMT.BUSINESS_HOURS.DAY.UNAVAILABLE') }}
      </span>
    </td>
    <td class="block lg:table-cell lg:py-1 lg:pe-3">
      <span
        v-if="isDayEnabled && !hasError"
        class="label bg-n-blue-3 text-n-blue-11 text-label-small inline-block px-2 py-1 rounded-lg cursor-default whitespace-nowrap"
      >
        {{ totalHours }}
      </span>
    </td>
  </tr>
</template>
