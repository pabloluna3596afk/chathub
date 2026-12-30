<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import CalendarAPI from 'dashboard/api/integrations/calendar';
import CalendarBooking, {
  CalendarResourcesAPI,
  CalendarServicesAPI,
} from 'dashboard/api/integrations/calendarBooking';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import { addDaysKey } from 'dashboard/helper/calendarTime';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import DateField from 'dashboard/components-next/date-field/DateField.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';

const props = defineProps({
  date: { type: String, required: true },
  event: { type: Object, default: null },
  disabled: Boolean,
});
const emit = defineEmits([
  'mode',
  'service',
  'selection',
  'update:date',
  'blocked',
]);
const { t, locale } = useI18n();
const {
  timezoneLabel,
  dateAndTimeParts,
  todayKey,
  formatTime,
  formatEventWhen,
  rangeFromStartEnd,
} = useCalendarTime();
const request = useAbortableRequest();
const loadingCatalog = ref(true);
const availabilityCache = new Map();
let activeQuery = '';
const catalogError = ref(false);
const error = ref(false);
const incomplete = ref(false);
const services = ref([]);
const resources = ref([]);
const serviceId = ref('');
const personId = ref('');
const placeId = ref('');
const slots = ref([]);
const chosen = ref(null);
const otherDay = ref(false);
const showAllTimes = ref(false);
const INITIAL_TIMES = 4;
const AFTERNOON_START_HOUR = 12;
const EVENING_START_HOUR = 18;
const NEXT_DAYS = 30;
const MAX_EVENT_RANGE_MS = 7 * 24 * 60 * 60 * 1000;
const nextAvailableDate = ref('');
const service = computed(() =>
  services.value.find(item => item.id === serviceId.value)
);
const enabled = computed(
  () => Boolean(props.event) || services.value.length > 0
);
const people = computed(() =>
  resources.value.filter(
    item =>
      item.kind !== 'place' &&
      service.value?.calendar_resource_ids.includes(item.id)
  )
);
const places = computed(() =>
  resources.value.filter(
    item =>
      item.kind === 'place' &&
      service.value?.calendar_resource_ids.includes(item.id)
  )
);
const missingAssignments = computed(
  () =>
    !props.event &&
    Boolean(service.value) &&
    !people.value.length &&
    !places.value.length
);
const personOptions = computed(() => [
  {
    value: '',
    label: t('APPOINTMENTS_SETUP.ANYONE'),
    icon: 'i-lucide-users',
  },
  ...people.value.map(item => ({
    value: item.id,
    label: item.name,
    thumbnail: { name: item.name, src: item.thumbnail },
  })),
]);
const dayLabel = date => {
  if (date === todayKey()) return t('APPOINTMENTS_SETUP.TODAY');
  if (date === addDaysKey(todayKey(), 1))
    return t('APPOINTMENTS_SETUP.TOMORROW');
  return new Intl.DateTimeFormat(locale.value, {
    weekday: 'short',
    day: 'numeric',
    month: 'short',
    timeZone: 'UTC',
  }).format(new Date(`${date}T12:00:00Z`));
};
const selectedDayLabel = computed(() =>
  new Intl.DateTimeFormat(locale.value, {
    weekday: 'short',
    day: 'numeric',
    month: 'short',
    timeZone: 'UTC',
  }).format(new Date(`${props.date}T12:00:00Z`))
);
const dayOptions = computed(() =>
  [0, 1, 2].map(offset => {
    const date = addDaysKey(todayKey(), offset);
    return { date, label: dayLabel(date) };
  })
);
const uniqueSlotsFor = candidates => {
  const result = new Map();
  const duration = props.event
    ? (new Date(props.event.end) - new Date(props.event.start)) / 60000
    : service.value?.duration_minutes;
  const step = Math.max(15, Math.min(30, duration || 30));
  candidates.forEach(slot => {
    const [hour, minute] = formatTime(slot.start).split(':').map(Number);
    if ((hour * 60 + minute) % step !== 0) return;
    if (!result.has(slot.start)) result.set(slot.start, slot);
  });
  return [...result.values()];
};
const uniqueSlots = computed(() => uniqueSlotsFor(slots.value));
const chosenLabel = computed(() => {
  if (!chosen.value) return '';
  const person = resources.value.find(
    item => item.id === chosen.value.calendar_resource_id
  );
  return [
    `${formatEventWhen(chosen.value.start, locale.value)}–${formatTime(chosen.value.end)}`,
    person?.name,
  ]
    .filter(Boolean)
    .join(' · ');
});
const timeGroups = computed(() => {
  const visible = showAllTimes.value
    ? uniqueSlots.value
    : uniqueSlots.value.slice(0, INITIAL_TIMES);
  if (!otherDay.value) return [{ label: 'upcoming', slots: visible }];
  return ['MORNING', 'AFTERNOON', 'EVENING']
    .map((label, index) => ({
      label,
      slots: visible.filter(slot => {
        const hour = Number(formatTime(slot.start).split(':')[0]);
        const group =
          hour < AFTERNOON_START_HOUR
            ? 0
            : Number(hour >= EVENING_START_HOUR) + 1;
        return group === index;
      }),
    }))
    .filter(group => group.slots.length);
});
const load = async () => {
  if (loadingCatalog.value) return;
  const query = JSON.stringify([
    props.date,
    serviceId.value,
    personId.value,
    placeId.value,
    otherDay.value,
  ]);
  if (activeQuery === query) return;
  activeQuery = query;
  request.abort();
  slots.value = [];
  nextAvailableDate.value = '';
  chosen.value = null;
  emit('selection', null);
  error.value = false;
  incomplete.value = false;
  if (
    !enabled.value ||
    missingAssignments.value ||
    (!props.event &&
      (!service.value || (places.value.length > 1 && !placeId.value)))
  )
    return;
  const first = rangeFromStartEnd(props.date, '00:00', '23:59').start;
  const boundary = offset =>
    rangeFromStartEnd(addDaysKey(props.date, offset), '00:00', '00:01').start;
  const last = boundary(1);
  try {
    await request.run(async signal => {
      const fetchAvailability = async (from, to, person) => {
        const params = props.event
          ? {
              connection_id: props.event.connection_id,
              calendar_id: props.event.calendar_id,
              event_id: props.event.id,
              from,
              to,
            }
          : {
              calendar_service_id: serviceId.value,
              ...(person ? { calendar_resource_id: person } : {}),
              ...(placeId.value ? { calendar_place_id: placeId.value } : {}),
              from,
              to,
            };
        const key = JSON.stringify(params);
        if (availabilityCache.has(key)) return availabilityCache.get(key);
        const response = props.event
          ? await CalendarAPI.getEventAvailability(params, { signal })
          : await CalendarBooking.availability(params, { signal });
        if (
          !signal.aborted &&
          !response.data.unavailable_calendar_ids?.length
        ) {
          availabilityCache.set(key, response.data);
        }
        return response.data;
      };
      const publish = data => {
        slots.value = [
          ...new Map(
            [...slots.value, ...data.payload].map(slot => [
              `${slot.start}:${slot.calendar_resource_id}`,
              slot,
            ])
          ).values(),
        ].sort(
          (a, b) =>
            a.start.localeCompare(b.start) ||
            (a.calendar_resource_id || 0) - (b.calendar_resource_id || 0)
        );
        if (data.unavailable_calendar_ids?.length) incomplete.value = true;
      };
      const loadPerson = async person => {
        let ranges = props.event
          ? [2, 7, 14, 21, 28, NEXT_DAYS]
          : [2, 7, NEXT_DAYS];
        if (otherDay.value) ranges = [1];
        let from = first;
        const candidates = [];
        try {
          for (let index = 0; index < ranges.length; index += 1) {
            if (signal.aborted) return;
            const boundaryTime = boundary(ranges[index]);
            const to = props.event
              ? new Date(
                  Math.min(
                    new Date(boundaryTime).getTime(),
                    new Date(from).getTime() + MAX_EVENT_RANGE_MS
                  )
                ).toISOString()
              : boundaryTime;
            // eslint-disable-next-line no-await-in-loop
            const data = await fetchAvailability(from, to, person);
            if (signal.aborted) return;
            publish(data);
            candidates.push(...data.payload);
            if (
              data.unavailable_calendar_ids?.length ||
              uniqueSlotsFor(candidates).length >= INITIAL_TIMES
            )
              return;
            from = to;
          }
          if (!otherDay.value || candidates.length) return;
          let cursor = new Date(last).getTime();
          const end = new Date(boundary(NEXT_DAYS + 1)).getTime();
          while (cursor < end) {
            const next = props.event
              ? Math.min(cursor + MAX_EVENT_RANGE_MS, end)
              : end;
            // eslint-disable-next-line no-await-in-loop
            const upcoming = await fetchAvailability(
              new Date(cursor).toISOString(),
              new Date(next).toISOString(),
              person
            );
            if (signal.aborted) return;
            if (upcoming.unavailable_calendar_ids?.length) {
              incomplete.value = true;
              return;
            }
            if (upcoming.payload.length) {
              const slot = upcoming.payload.sort((a, b) =>
                a.start.localeCompare(b.start)
              )[0];
              const date = dateAndTimeParts(slot.start).date;
              if (!nextAvailableDate.value || date < nextAvailableDate.value)
                nextAvailableDate.value = date;
              return;
            }
            cursor = next;
          }
        } catch {
          if (!signal.aborted) error.value = true;
        }
      };
      const selectedPeople =
        !props.event && !personId.value && people.value.length > 1
          ? people.value.map(person => person.id)
          : [personId.value];
      await Promise.all(selectedPeople.map(loadPerson));
    });
  } catch {
    if (activeQuery === query) error.value = true;
  } finally {
    if (activeQuery === query) activeQuery = '';
  }
};
const loadCatalog = async () => {
  emit('blocked', true);
  loadingCatalog.value = true;
  catalogError.value = false;
  try {
    const [offerings, peopleResponse] = await Promise.all([
      CalendarServicesAPI.get(),
      CalendarResourcesAPI.get(),
    ]);
    services.value = offerings.data.payload.filter(item => item.active);
    resources.value = peopleResponse.data.payload.filter(item => item.active);
    serviceId.value =
      props.event?.calendar_service_id || services.value[0]?.id || '';
    emit('mode', enabled.value);
  } catch {
    catalogError.value = true;
  } finally {
    loadingCatalog.value = false;
    emit('blocked', catalogError.value);
  }
};
watch(serviceId, value => {
  emit('service', value);
  personId.value = '';
  placeId.value = '';
});
watch([() => props.date, serviceId, personId, placeId, loadingCatalog], load);
const showOtherTimes = () => {
  otherDay.value = true;
  showAllTimes.value = true;
  load();
};
const slotLabel = slot => {
  const day = dateAndTimeParts(slot.start).date;
  const time = formatTime(slot.start);
  return otherDay.value ? time : `${dayLabel(day)} ${time}`;
};
const select = slot => {
  chosen.value = slot;
  emit('selection', {
    ...slot,
    calendar_service_id: serviceId.value || undefined,
    summary: slot.summary || service.value?.name,
    person: resources.value.find(item => item.id === slot.calendar_resource_id),
  });
};
onMounted(loadCatalog);
</script>

<template>
  <div
    v-if="loadingCatalog"
    role="status"
    class="flex min-h-[22rem] items-start gap-2 text-body-main text-n-slate-11 sm:min-h-[16.5rem]"
  >
    <Spinner />{{ $t('APPOINTMENTS_SETUP.LOADING_TIMES') }}
  </div>
  <div
    v-else-if="catalogError"
    role="alert"
    class="flex flex-wrap items-center gap-2 text-body-main text-n-ruby-11"
  >
    {{ $t('APPOINTMENTS_SETUP.ERROR')
    }}<Button
      type="button"
      intent="secondary"
      :label="$t('APPOINTMENTS_SETUP.RETRY')"
      @click="loadCatalog"
    />
  </div>
  <p
    v-else-if="!enabled"
    class="m-0 text-body-main text-n-slate-11"
    role="status"
  >
    {{ $t('APPOINTMENTS_SETUP.EMPTY_SERVICES') }}
  </p>
  <div
    v-else-if="enabled"
    class="flex min-h-[22rem] flex-col gap-3 sm:min-h-[16.5rem]"
    data-testid="event-booking-picker"
  >
    <div v-if="!event && services.length > 0" class="flex flex-col gap-1.5">
      <div class="text-body-main text-n-slate-11">
        {{ $t('APPOINTMENTS_SETUP.SERVICE') }}
      </div>
      <div class="flex flex-wrap gap-2">
        <Button
          v-for="item in services"
          :key="item.id"
          type="button"
          intent="secondary"
          :label="`${item.name} · ${$t('APPOINTMENTS_SETUP.DURATION_VALUE', { count: item.duration_minutes })}`"
          :color="serviceId === item.id ? 'blue' : null"
          :variant="serviceId === item.id ? 'faded' : null"
          :is-selected="serviceId === item.id"
          :aria-pressed="serviceId === item.id"
          :disabled="disabled"
          @click="serviceId = item.id"
        />
      </div>
    </div>
    <div
      v-if="
        !event &&
        people.length > 1 &&
        service?.selection_mode !== 'first_available'
      "
      class="flex w-fit max-w-full flex-col gap-1.5 text-body-main text-n-slate-11"
    >
      <span>{{ $t('APPOINTMENTS_SETUP.PERSON') }}</span>
      <ComboBox
        v-model="personId"
        chat-menu
        compact-rows
        show-thumbnails
        :options="personOptions"
        :placeholder="$t('APPOINTMENTS_SETUP.PERSON')"
        :aria-label="$t('APPOINTMENTS_SETUP.PERSON')"
        :disabled="disabled"
      />
    </div>
    <ComboBox
      v-if="!event && places.length > 1"
      v-model="placeId"
      :options="places.map(item => ({ value: item.id, label: item.name }))"
      :label="$t('APPOINTMENTS_SETUP.PLACE')"
      :disabled="disabled"
      :allow-deselect="false"
    />
    <div v-if="otherDay" class="flex flex-col gap-1.5">
      <div
        class="flex flex-wrap items-baseline gap-2 text-body-main text-n-slate-11"
      >
        <div>
          {{ $t('APPOINTMENTS_SETUP.DAY') }}
        </div>
        <div class="text-xs">
          {{ timezoneLabel }}
        </div>
      </div>
      <div class="flex flex-wrap gap-2">
        <Button
          v-for="day in dayOptions"
          :key="day.date"
          type="button"
          intent="secondary"
          :label="day.label"
          :is-selected="date === day.date"
          :aria-pressed="date === day.date"
          :disabled="disabled"
          @click="emit('update:date', day.date)"
        />
      </div>
      <DateField
        v-if="otherDay"
        compact
        :model-value="date"
        :disabled="disabled"
        @update:model-value="emit('update:date', $event)"
      />
    </div>
    <p
      v-if="event"
      class="m-0 text-body-main text-n-slate-11"
      data-testid="previous-appointment-time"
    >
      {{
        $t('APPOINTMENTS_SETUP.BEFORE', {
          when: formatEventWhen(event.start, locale),
        })
      }}
    </p>
    <p
      v-if="missingAssignments"
      role="status"
      class="m-0 text-body-main text-n-slate-11"
    >
      {{ $t('APPOINTMENTS_SETUP.MISSING_SERVICE_PEOPLE') }}
    </p>
    <div v-else-if="event || service" class="flex flex-col gap-1.5">
      <div
        class="flex flex-wrap items-baseline justify-between gap-x-3 gap-y-1 text-body-main text-n-slate-12"
      >
        <div>
          {{
            $t(
              otherDay
                ? 'APPOINTMENTS_SETUP.FREE_TIMES'
                : 'CITAS_SIMPLE.NEXT_TIMES'
            )
          }}
        </div>
        <div v-if="otherDay">
          {{ selectedDayLabel }}
        </div>
        <div class="text-xs text-n-slate-11">
          {{ timezoneLabel }}
        </div>
      </div>
      <div
        v-if="request.isPending.value"
        role="status"
        class="flex items-center gap-2 text-body-main text-n-slate-11"
      >
        <Spinner />{{ $t('APPOINTMENTS_SETUP.LOADING_TIMES') }}
      </div>
      <div
        v-else-if="error || incomplete"
        role="alert"
        class="flex flex-wrap items-center gap-2 text-body-main text-n-ruby-11"
      >
        {{ $t('APPOINTMENTS_SETUP.TIMES_ERROR')
        }}<Button
          type="button"
          intent="secondary"
          :label="$t('APPOINTMENTS_SETUP.RETRY')"
          @click="load"
        />
      </div>
      <div
        v-if="
          uniqueSlots.length ||
          (!error && !incomplete && !request.isPending.value)
        "
        class="flex flex-col gap-3"
      >
        <div
          v-for="group in timeGroups"
          :key="group.label"
          class="flex flex-col gap-1.5"
        >
          <span v-if="otherDay" class="text-xs text-n-slate-11">{{
            $t(`APPOINTMENTS_SETUP.${group.label}`)
          }}</span>
          <div class="flex flex-wrap gap-2">
            <Button
              v-for="slot in group.slots"
              :key="slot.start"
              type="button"
              intent="secondary"
              :label="slotLabel(slot)"
              :is-selected="chosen?.start === slot.start"
              :color="chosen?.start === slot.start ? 'blue' : null"
              :variant="chosen?.start === slot.start ? 'faded' : null"
              :aria-pressed="chosen?.start === slot.start"
              :disabled="disabled"
              @click="select(slot)"
            />
          </div>
        </div>
        <Button
          v-if="!otherDay"
          type="button"
          intent="link"
          class="self-start"
          :label="$t('CITAS_SIMPLE.OTHER_TIME')"
          @click="showOtherTimes"
        />
        <p
          v-if="
            !request.isPending.value &&
            !uniqueSlots.length &&
            (event || service)
          "
          class="m-0 text-body-main text-n-slate-11"
        >
          {{ $t('APPOINTMENTS_SETUP.NO_TIMES') }}
        </p>
        <Button
          v-if="!uniqueSlots.length && nextAvailableDate"
          type="button"
          intent="link"
          class="self-start"
          :disabled="disabled"
          :label="
            $t('APPOINTMENTS_SETUP.NEXT_AVAILABLE_DAY', {
              day: new Intl.DateTimeFormat(locale, {
                weekday: 'long',
                day: 'numeric',
                month: 'short',
                timeZone: 'UTC',
              }).format(new Date(`${nextAvailableDate}T12:00:00Z`)),
            })
          "
          @click="emit('update:date', nextAvailableDate)"
        />
        <p
          v-else-if="!request.isPending.value && !uniqueSlots.length"
          class="m-0 text-body-main text-n-slate-11"
        >
          {{ $t('APPOINTMENTS_SETUP.NO_UPCOMING_TIMES') }}
        </p>
      </div>
    </div>
    <p
      v-if="chosen"
      class="m-0 text-body-main text-n-slate-12"
      aria-live="polite"
    >
      {{ chosenLabel }}
    </p>
  </div>
</template>
