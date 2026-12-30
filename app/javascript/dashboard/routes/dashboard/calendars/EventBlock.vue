<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import AppointmentOriginLogo from 'dashboard/components/widgets/conversation/AppointmentOriginLogo.vue';

import {
  calendarEventStyle,
  isCancelledEvent,
} from 'dashboard/helper/appointmentStatus';

import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
const props = defineProps({
  event: { type: Object, required: true },
  compact: { type: Boolean, default: false },
});

const emit = defineEmits(['select']);

const { calendarEventTooltip } = useCalendarTime();
const extraDetails = computed(() =>
  [props.event.calendar_place_name, props.event.location]
    .filter(Boolean)
    .join(' ? ')
);

const { t } = useI18n();
const APPOINTMENT_TITLE_PREFIX = /^(?:Cita|Appointment)\s*·\s*/i;
const displayTitle = computed(() =>
  props.compact
    ? props.event.summary.replace(APPOINTMENT_TITLE_PREFIX, '')
    : props.event.summary
);
</script>

<template>
  <button
    type="button"
    class="relative col-start-1 z-[1] flex min-w-0 flex-col overflow-hidden rounded-md px-2 py-0.5 text-start text-n-slate-12 hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
    :class="event.personSurface || 'bg-n-surface-1/60'"
    :title="extraDetails || undefined"
    :aria-label="calendarEventTooltip(event, t)"
    @click.stop="emit('select', event)"
  >
    <span
      v-if="event.personColor"
      class="absolute inset-y-0 start-0 w-[0.1875rem]"
      :class="event.personColor"
      aria-hidden="true"
    />
    <span class="flex w-full min-w-0 items-center gap-1 text-xs leading-tight">
      <Avatar
        v-if="
          event.contact && !compact && (!event.rowSpan || event.rowSpan >= 30)
        "
        :name="event.contact.name || event.contact.email || ''"
        :src="event.contact.thumbnail || ''"
        :size="14"
        rounded-full
      />
      <span
        class="min-w-0 flex-1 truncate"
        :class="{ 'line-through': isCancelledEvent(event) }"
        >{{ event.contact?.name || event.contact?.email || displayTitle }}</span
      >
      <template v-if="event.rowSpan && event.rowSpan < 30"
        ><span class="shrink-0">{{ event.timeLabel }}</span
        ><Avatar
          v-if="event.personName"
          :name="event.personName"
          :src="event.personThumbnail || ''"
          :size="12"
          rounded-full
      /></template>
      <span
        v-if="event.appointment_status === 'pending_confirmation'"
        class="size-1.5 shrink-0 rounded-full"
        :class="calendarEventStyle(event).dot"
        aria-hidden="true"
      />
    </span>
    <span
      v-if="!event.rowSpan || event.rowSpan >= 30"
      class="flex w-full min-w-0 items-center gap-1 text-xs leading-tight"
    >
      <span class="shrink-0">{{ event.timeLabel }}</span
      ><span v-if="event.contact && !compact" class="min-w-0 flex-1 truncate">{{
        event.calendar_service_name || event.summary
      }}</span>
      <Avatar
        v-if="event.personName || event.calendar_resource_name"
        class="ms-auto shrink-0"
        :name="event.personName || event.calendar_resource_name"
        :src="event.personThumbnail || ''"
        :size="14"
        rounded-full
      />
      <AppointmentOriginLogo
        v-else
        :origin="event.origin"
        :size="12"
        class="ms-auto shrink-0"
      />
    </span>
    <span
      v-if="!compact && event.rowSpan > 45 && event.personName"
      class="truncate text-xs text-n-slate-11"
      >{{ event.personName }}</span
    >
  </button>
</template>
