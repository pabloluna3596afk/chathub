<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import { calendarEventStyle } from 'dashboard/helper/appointmentStatus';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import googleMeetIcon from 'dashboard/assets/images/integrations/google-meet.svg';

const props = defineProps({
  event: { type: Object, required: true },
  calendarLabel: { type: String, required: true },
});
const { locale } = useI18n();
const { formatEventWhen, formatTime, timezoneLabel } = useCalendarTime();
const status = computed(() =>
  (props.event.appointment_status || 'confirmed').toUpperCase()
);
const invitationColor = computed(() => {
  if (props.event.invitation_status === 'accepted')
    return 'bg-n-teal-3 text-n-teal-11';
  if (props.event.invitation_status === 'declined')
    return 'bg-n-ruby-3 text-n-ruby-11';
  return 'bg-n-amber-3 text-n-amber-11';
});
</script>

<template>
  <dl
    class="grid grid-cols-[6rem_minmax(0,1fr)] gap-x-3 gap-y-3 text-body-main text-n-slate-12 [&>dd]:m-0 [&>dd]:min-w-0 [&>dd]:break-words"
    data-testid="appointment-readonly"
  >
    <dt class="text-n-slate-11">
      {{ $t('SIDEBAR.CALENDAR_PAGE.MODAL.DATE') }}
    </dt>
    <dd>
      {{ formatEventWhen(event.start, locale) }}–{{ formatTime(event.end)
      }}<span class="mt-1 block text-xs text-n-slate-11">{{
        timezoneLabel
      }}</span>
    </dd>
    <template v-if="event.calendar_resource_name">
      <dt class="text-n-slate-11">{{ $t('APPOINTMENTS_SETUP.PEOPLE') }}</dt>
      <dd class="flex items-center gap-2">
        <Avatar
          :name="event.calendar_resource_name"
          :size="24"
          rounded-full
        />{{ event.calendar_resource_name }}
      </dd>
    </template>
    <template v-if="event.contact">
      <dt class="text-n-slate-11">
        {{ $t('SIDEBAR.CALENDAR_PAGE.MODAL.CONTACT') }}
      </dt>
      <dd class="flex items-center gap-2">
        <Avatar
          :name="
            event.contact.name ||
            event.contact.email ||
            $t('SIDEBAR.CALENDAR_PAGE.MODAL.CONTACT')
          "
          :src="event.contact.thumbnail || ''"
          :size="24"
          rounded-full
        /><span>{{
          [event.contact.name, event.contact.email].filter(Boolean).join(' · ')
        }}</span>
      </dd>
    </template>
    <dt class="text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.STATUS') }}
    </dt>
    <dd>
      <span
        class="inline-flex items-center gap-1.5 rounded-md px-2 py-0.5 text-xs"
        :class="calendarEventStyle(event).surface"
        ><span
          class="size-2 rounded-full"
          :class="calendarEventStyle(event).dot"
        />{{ $t(`SIDEBAR.CALENDAR_PAGE.STATUS.${status}`) }}</span
      ><span
        v-if="event.booking_source === 'ai'"
        class="ms-2 inline-flex items-center gap-1 text-xs text-n-iris-11"
        ><Icon icon="i-lucide-sparkles" class="size-3" />{{
          $t('SIDEBAR.CALENDAR_PAGE.MODAL.AI_BOOKED')
        }}</span
      >
    </dd>
    <template v-if="event.calendar_place_name">
      <dt class="text-n-slate-11">{{ $t('APPOINTMENTS_SETUP.PLACE') }}</dt>
      <dd class="flex items-center gap-2">
        <Icon icon="i-lucide-building-2" class="size-3.5" />{{
          event.calendar_place_name
        }}
      </dd>
    </template>
    <template v-if="event.invitation_status">
      <dt class="text-n-slate-11">
        {{ $t('CALENDAR_INVITATION.MODAL.GOOGLE_INVITATION') }}
      </dt>
      <dd>
        <span
          class="inline-flex items-center gap-1.5 rounded-md px-2 py-0.5 text-xs"
          :class="invitationColor"
          data-testid="google-invitation-status"
          >{{
            $t(
              `CALENDAR_INVITATION.MODAL.INVITATION_STATES.${event.invitation_status.toUpperCase()}`
            )
          }}</span
        >
      </dd>
    </template>
    <dt class="text-n-slate-11">{{ $t('SIDEBAR.CALENDAR_PAGE.CALENDAR') }}</dt>
    <dd>{{ calendarLabel }}</dd>
    <dt class="text-n-slate-11">
      {{ $t('CALENDAR_INVITATION.MODAL.MEETING_TYPE') }}
    </dt>
    <dd>
      <a
        v-if="event.meet_link"
        :href="event.meet_link"
        target="_blank"
        rel="noopener noreferrer"
        class="ui-link inline-flex items-center gap-2"
        data-testid="appointment-meet-link"
        ><img :src="googleMeetIcon" alt="Google Meet" class="size-3.5" />{{
          $t('CALENDAR_INVITATION.MODAL.INCLUDE_MEET')
        }}</a
      ><span v-else class="text-n-slate-11">{{
        $t('CALENDAR_INVITATION.MODAL.NO_VIDEO_LINK')
      }}</span>
    </dd>
  </dl>
</template>
