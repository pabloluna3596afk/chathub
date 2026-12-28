<script setup>
import {
  calendarEventStyle,
  isCancelledEvent,
} from 'dashboard/helper/appointmentStatus';
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useNow } from '@vueuse/core';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import { appointmentOriginLabel } from 'dashboard/helper/calendarLabels';
import AppointmentParticipants from './AppointmentParticipants.vue';
import AppointmentOriginLogo from 'dashboard/components/widgets/conversation/AppointmentOriginLogo.vue';

const props = defineProps({
  groups: {
    type: Array,
    default: () => [],
  },
});

const emit = defineEmits(['event-click']);

const {
  calendarEventTooltip,
  compareEventsByStart,
  formatTime,
  isEventPast,
  todayKey,
} = useCalendarTime();

const { t } = useI18n();

const scrollRoot = ref(null);
const now = useNow({ interval: 60_000 });

const daysWithEvents = computed(() =>
  props.groups
    .map(group => ({
      ...group,
      events: (group.events || [])
        .filter(event => !isCancelledEvent(event))
        .sort(compareEventsByStart),
    }))
    .filter(group => group.events.length)
);
const agendaSections = computed(() =>
  [false, true]
    .map(past => ({
      past,
      groups: daysWithEvents.value
        .map(group => ({
          ...group,
          events: group.events.filter(
            event => isEventPast(event, now.value.getTime()) === past
          ),
        }))
        .filter(group => group.events.length),
    }))
    .filter(section => section.groups.length)
);

const deletedEvents = computed(() =>
  props.groups.flatMap(group =>
    (group.events || []).filter(event => isCancelledEvent(event))
  )
);

watch(
  () => props.groups,
  async () => {
    await nextTick();
    if (scrollRoot.value) scrollRoot.value.scrollTop = 0;
  },
  { immediate: true }
);
</script>

<template>
  <aside
    ref="scrollRoot"
    class="hidden xl:flex flex-col w-64 shrink-0 overflow-auto px-3 py-4"
  >
    <h2 class="px-1 mb-3 text-sm font-medium text-n-slate-12 shrink-0">
      {{ $t('SIDEBAR.CALENDAR_PAGE.AGENDA') }}
    </h2>
    <p v-if="!daysWithEvents.length" class="px-1 text-sm text-n-slate-11">
      {{ $t('SIDEBAR.CALENDAR_PAGE.NO_EVENTS') }}
    </p>
    <div v-else class="flex flex-col gap-5" data-testid="upcoming-agenda">
      <component
        :is="section.past ? 'details' : 'div'"
        v-for="section in agendaSections"
        :key="String(section.past)"
        class="flex flex-col gap-5"
      >
        <summary
          v-if="section.past"
          class="mb-3 cursor-pointer px-1 text-xs font-medium text-n-slate-11"
        >
          {{ $t('CONVERSATION_SIDEBAR.CALENDAR.PAST') }}
        </summary>
        <section v-for="group in section.groups" :key="group.key">
          <h3
            class="flex items-center justify-between px-1 mb-2 text-xs font-medium capitalize"
            :class="
              group.key === todayKey(now) ? 'text-n-blue-11' : 'text-n-slate-11'
            "
          >
            {{ group.label }}
            <span
              class="rounded bg-n-alpha-2 px-1.5 py-0.5 text-n-slate-11 tabular-nums"
              >{{ group.events.length }}</span
            >
          </h3>
          <div class="flex flex-col gap-2">
            <button
              v-for="event in group.events"
              :id="`agenda-event-${event.id}`"
              :key="event.id"
              type="button"
              class="relative flex w-full flex-col gap-1 overflow-hidden rounded-lg border border-n-weak bg-n-solid-1 p-2 text-start hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
              :title="calendarEventTooltip(event, t)"
              :aria-label="
                [
                  calendarEventTooltip(event, t),
                  appointmentOriginLabel(event.origin, t),
                  event.origin?.by_captain
                    ? t('CONVERSATION_SIDEBAR.CALENDAR.ORIGIN.CAPTAIN')
                    : '',
                ]
                  .filter(Boolean)
                  .join('\n')
              "
              @click="emit('event-click', event)"
            >
              <span
                v-if="event.personColor"
                class="absolute inset-y-0 start-0 w-[0.1875rem]"
                :class="event.personColor"
                aria-hidden="true"
              />
              <AppointmentParticipants :event="event" compact>
                <template #leading>
                  <span class="shrink-0 text-xs tabular-nums">{{
                    event.all_day
                      ? $t('SIDEBAR.CALENDAR_PAGE.ALL_DAY')
                      : formatTime(event.start)
                  }}</span>
                  <span class="text-n-slate-10" aria-hidden="true">·</span>
                </template>
                <template #trailing>
                  <span
                    class="ms-auto size-1.5 shrink-0 rounded-full"
                    :class="calendarEventStyle(event).dot"
                    aria-hidden="true"
                  />
                </template>
                <template
                  v-if="
                    event.appointment_status &&
                    event.appointment_status !== 'confirmed'
                  "
                  #status
                >
                  ·
                  {{
                    $t(
                      `SIDEBAR.CALENDAR_PAGE.STATUS.${event.appointment_status.toUpperCase()}`
                    )
                  }}
                </template>
              </AppointmentParticipants>
            </button>
          </div>
        </section>
      </component>
    </div>
    <section v-if="deletedEvents.length" class="mt-6 pt-4">
      <h3 class="px-1 mb-2 text-xs font-medium text-n-ruby-11">
        {{ $t('SIDEBAR.CALENDAR_PAGE.DELETED_SECTION') }}
      </h3>
      <div class="flex flex-col gap-0.5">
        <button
          v-for="event in deletedEvents"
          :key="event.id"
          type="button"
          class="flex w-full items-start gap-2 rounded-lg px-1 py-1.5 text-start hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
          :title="calendarEventTooltip(event, t)"
          :aria-label="
            [
              calendarEventTooltip(event, t),
              appointmentOriginLabel(event.origin, t),
              event.origin?.by_captain
                ? t('CONVERSATION_SIDEBAR.CALENDAR.ORIGIN.CAPTAIN')
                : '',
            ]
              .filter(Boolean)
              .join('\n')
          "
          @click="emit('event-click', event)"
        >
          <span
            class="mt-1.5 size-2 shrink-0 rounded-full bg-n-ruby-9"
            aria-hidden="true"
          />
          <span class="w-12 shrink-0 text-xs tabular-nums text-n-slate-11">{{
            event.all_day
              ? $t('SIDEBAR.CALENDAR_PAGE.ALL_DAY')
              : formatTime(event.start)
          }}</span>
          <span class="min-w-0 flex-1">
            <span class="block text-xs font-medium text-n-ruby-11">
              {{ $t('SIDEBAR.CALENDAR_PAGE.DELETED') }}
            </span>
            <span class="flex items-center gap-1">
              <span
                class="min-w-0 flex-1 truncate text-sm text-n-ruby-11 line-through"
                >{{ event.summary }}</span
              >
              <AppointmentOriginLogo
                single-icon
                class="ms-auto shrink-0"
                :origin="event.origin"
                :size="14"
              />
            </span>
            <span
              v-if="event.deleted_by?.name"
              class="block text-xs text-n-slate-11 truncate"
              >{{ event.deleted_by.name }}</span
            >
            <span
              v-if="event.deleted_note"
              class="block text-xs text-n-ruby-11 truncate"
            >
              {{ event.deleted_note }}
            </span>
          </span>
        </button>
      </div>
    </section>
  </aside>
</template>
