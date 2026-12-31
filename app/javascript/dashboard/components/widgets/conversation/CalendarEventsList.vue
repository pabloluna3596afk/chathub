<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useAppointmentEvents } from 'dashboard/composables/useAppointmentEvents';
import { useAppointmentClock } from 'dashboard/composables/useAppointmentClock';
import { useI18n } from 'vue-i18n';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import CalendarAPI from 'dashboard/api/integrations/calendar';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import EventModal from 'dashboard/routes/dashboard/calendars/EventModal.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import { useCalendarCancelledVisibility } from 'dashboard/helper/useCalendarCancelledVisibility';
import AppointmentCreatorAvatar from './AppointmentCreatorAvatar.vue';
import AppointmentOriginLogo from './AppointmentOriginLogo.vue';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';

import {
  calendarEventStyle,
  isCancelledEvent,
  visibleCalendarEvents,
  appointmentStatusKey,
  invitationStatusKey,
} from 'dashboard/helper/appointmentStatus';

const props = defineProps({
  contactView: { type: Boolean, default: false },
  errorShownElsewhere: { type: Boolean, default: false },
  notifyByDefault: { type: Boolean, default: false },
  conversationId: {
    type: [Number, String],
    default: null,
  },
  contactId: {
    type: [Number, String],
    default: null,
  },
  contactEmail: { type: String, default: '' },
  contactPhoneNumber: { type: String, default: null },
  contactName: {
    type: String,
    default: '',
  },
});

const emit = defineEmits(['saved', 'countChange', 'eventsChange']);

const { timezone, formatEventWhen, isUpcomingEvent } = useCalendarTime();

const { t, locale } = useI18n();
const {
  events,
  hasError,
  isLoading,
  load: loadEvents,
} = useAppointmentEvents({
  context: () => (props.contactView ? props.contactId : props.conversationId),
  contactId: () => props.contactId,
  fetchEvents: signal =>
    props.contactView
      ? CalendarAPI.getContactEvents(props.contactId, { signal })
      : CalendarAPI.getConversationEvents(props.conversationId, { signal }),
});
const now = useAppointmentClock(events, timezone);
const connections = ref([]);
const connectionsError = ref(false);
const connectionRequest = useAbortableRequest();
const modalRef = ref(null);
const selectedConnectionId = ref('');

const { showCancelled } = useCalendarCancelledVisibility();
const visibleEvents = computed(() =>
  visibleCalendarEvents(events.value, showCancelled.value)
);
const hasEvents = computed(() => visibleEvents.value.length > 0);
const upcomingEvents = computed(() =>
  visibleEvents.value.filter(event => isUpcomingEvent(event, now.value))
);
// What already happened (or was cancelled) is kept short: title, date and that it is past.
const pastEvents = computed(() =>
  visibleEvents.value
    .filter(event => !isUpcomingEvent(event, now.value))
    .reverse()
);

const loadConnections = async () => {
  connectionsError.value = false;
  try {
    const response = await connectionRequest.run(signal =>
      CalendarAPI.getConnections({ signal })
    );
    if (!response) return;
    const { data } = response;
    connections.value = (data.payload || []).filter(
      item => item.provider === 'google'
    );
    selectedConnectionId.value = connections.value[0]
      ? String(connections.value[0].id)
      : '';
  } catch {
    connectionsError.value = true;
  }
};

const onSaved = event => {
  loadEvents();
  emit('saved', event);
};

const openCreate = async () => {
  if (!connections.value.length) {
    await loadConnections();
  }
  if (!connections.value.length) return;
  modalRef.value?.open({
    defaults: {
      connectionId: selectedConnectionId.value,
      conversationId: props.conversationId,
      contactId: props.contactId,
      contactName: props.contactName,
      contactEmail: props.contactEmail,
      contactPhoneNumber: props.contactPhoneNumber,
      sendToContact: props.notifyByDefault,
    },
  });
};

const openEvent = event => {
  if (props.contactView && !Object.hasOwn(event, 'read_only')) return;
  modalRef.value?.open({
    event,
    defaults: {
      conversationId: props.contactView
        ? event.conversation?.id || null
        : props.conversationId,
      contactId: props.contactId,
      contactName: props.contactName,
      contactEmail: props.contactEmail,
      contactPhoneNumber: props.contactPhoneNumber,
    },
  });
};

watch(
  () => props.conversationId,
  () => {
    modalRef.value?.close();
  }
);

onMounted(loadConnections);
// Count only resolved event data: request.isPending clears before the response is assigned.
watch([events, hasError], () => {
  emit(
    'countChange',
    isLoading.value || hasError.value ? null : events.value.length
  );
});
watch(
  [events, hasError, isLoading],
  () => {
    emit(
      'eventsChange',
      hasError.value || isLoading.value ? null : events.value
    );
  },
  { immediate: true }
);
defineExpose({ refresh: loadEvents, openCreate });
</script>

<template>
  <div>
    <div
      class="flex flex-wrap items-center justify-between gap-2"
      :class="contactView ? 'mb-2' : 'px-4 pt-3 pb-2'"
    >
      <h4 v-if="contactView" class="text-sm font-medium text-n-slate-12">
        {{ $t('CONTACTS_LAYOUT.DETAILS.APPOINTMENTS') }}
        <span
          v-if="!isLoading && !hasError"
          class="ms-1 text-xs font-normal text-n-slate-11"
          >{{ events.length }}</span
        >
      </h4>
      <Button
        v-if="(!contactView || conversationId) && connections.length"
        intent="link"
        size="xs"
        icon="i-lucide-plus"
        :label="$t('CONVERSATION_SIDEBAR.CALENDAR.NEW')"
        :disabled="!connections.length"
        @click="openCreate"
      />
    </div>
    <div v-if="connectionsError" role="alert" class="text-sm text-n-ruby-11">
      <p>{{ t('SIDEBAR.CALENDAR_PAGE.LOAD_ERROR') }}</p>
      <Button
        intent="link"
        :label="t('CONVERSATION_SIDEBAR.CALENDAR.RETRY')"
        @click="loadConnections"
      />
    </div>
    <p
      v-else-if="
        contactView && !connectionRequest.isPending.value && !connections.length
      "
      class="text-sm text-n-slate-11"
    >
      {{ t('CONTACTS_LAYOUT.DETAILS.NO_CALENDAR_CONNECTION') }}
    </p>
    <label
      v-if="!contactView"
      class="flex items-center justify-between gap-2 px-4 pb-2 text-xs text-n-slate-11"
    >
      {{ $t('SIDEBAR.CALENDAR_PAGE.SHOW_CANCELLED') }}
      <Switch v-model="showCancelled" />
    </label>
    <div v-if="isLoading" class="flex justify-center p-8">
      <Spinner />
    </div>
    <template v-else-if="hasError">
      <div
        v-if="!errorShownElsewhere"
        role="alert"
        class="px-4 py-3 text-sm text-n-ruby-11"
      >
        <p>{{ t('CONVERSATION_SIDEBAR.CALENDAR.LOAD_ERROR') }}</p>
        <Button
          sm
          ghost
          :label="t('CONVERSATION_SIDEBAR.CALENDAR.RETRY')"
          @click="loadEvents"
        />
      </div>
    </template>
    <div
      v-else-if="!hasEvents && !(contactView && !connections.length)"
      :class="contactView ? 'py-1' : 'flex justify-center p-4'"
    >
      <p class="text-sm text-n-slate-11">
        {{
          contactView
            ? $t('CONTACTS_LAYOUT.DETAILS.NO_APPOINTMENTS')
            : $t('CONVERSATION_SIDEBAR.CALENDAR.EMPTY')
        }}
      </p>
    </div>
    <template v-else>
      <section v-if="upcomingEvents.length">
        <h5
          v-if="!contactView"
          class="px-4 pt-2 pb-1 m-0 text-xs font-medium text-n-slate-11"
        >
          {{ $t('CONVERSATION_SIDEBAR.CALENDAR.UPCOMING') }}
        </h5>
        <ul
          v-overlay-scrollbar
          class="max-h-[300px] overflow-y-auto list-none m-0 p-0"
        >
          <template v-for="event in upcomingEvents" :key="event.id">
            <li
              v-if="contactView"
              class="border-0 border-b border-solid border-n-weak last:border-b-0"
            >
              <button
                type="button"
                class="flex w-full min-w-0 items-start justify-between gap-2 rounded-md !px-0 py-2 text-start hover:bg-n-alpha-2"
                :disabled="!Object.hasOwn(event, 'read_only')"
                @click="openEvent(event)"
              >
                <span class="min-w-0">
                  <span class="block truncate text-ctl text-n-slate-12">{{
                    event.summary
                  }}</span>
                  <span class="block text-xs text-n-slate-11">{{
                    formatEventWhen(event.start, locale)
                  }}</span>
                </span>
                <span
                  v-if="appointmentStatusKey(event)"
                  class="shrink-0 whitespace-nowrap text-xs"
                  :class="calendarEventStyle(event).text"
                >
                  {{
                    $t(
                      `CONVERSATION_SIDEBAR.CALENDAR.STATUS.${appointmentStatusKey(event)}`
                    )
                  }}
                </span>
              </button>
            </li>
            <li v-else class="px-4 py-3">
              <button
                type="button"
                class="w-full rounded-md p-2 text-start"
                :class="calendarEventStyle(event).surface"
                :disabled="contactView && !Object.hasOwn(event, 'read_only')"
                @click="openEvent(event)"
              >
                <p class="flex items-center gap-1.5 text-sm text-n-slate-12">
                  <span class="flex-1 truncate">{{ event.summary }}</span>
                  <AppointmentOriginLogo :origin="event.origin" />
                  <AppointmentCreatorAvatar :creator="event.creator" />
                </p>
                <p
                  v-if="appointmentStatusKey(event)"
                  class="mt-0.5 text-[10px] font-medium uppercase tracking-wide"
                  :class="calendarEventStyle(event).text"
                >
                  {{
                    $t(
                      `CONVERSATION_SIDEBAR.CALENDAR.STATUS.${appointmentStatusKey(event)}`
                    )
                  }}
                </p>
                <p
                  v-if="invitationStatusKey(event)"
                  class="text-[10px] text-n-slate-11"
                  data-testid="invitation-status"
                >
                  {{
                    $t(
                      `CONVERSATION_SIDEBAR.CALENDAR.INVITATION.${invitationStatusKey(event)}`
                    )
                  }}
                </p>
                <p class="text-xs text-n-slate-11">
                  {{ formatEventWhen(event.start, locale) }}
                </p>
              </button>
            </li>
          </template>
        </ul>
      </section>
      <section v-if="pastEvents.length">
        <h5
          class="m-0 text-xs font-medium text-n-slate-11"
          :class="contactView ? 'pt-3 pb-1' : 'px-4 pt-3 pb-1'"
        >
          {{ $t('CONVERSATION_SIDEBAR.CALENDAR.PAST') }}
        </h5>
        <ul
          v-overlay-scrollbar
          class="max-h-[200px] overflow-y-auto list-none m-0 p-0"
        >
          <li
            v-for="event in pastEvents"
            :key="event.id"
            :class="[
              contactView ? 'py-1' : 'px-4 py-2',
              { 'bg-n-ruby-3/40': isCancelledEvent(event) },
            ]"
          >
            <button
              type="button"
              class="w-full rounded-md p-2 text-start"
              :class="calendarEventStyle(event).surface"
              :disabled="contactView && !Object.hasOwn(event, 'read_only')"
              @click="openEvent(event)"
            >
              <p
                class="text-sm truncate"
                :class="
                  isCancelledEvent(event)
                    ? 'text-n-ruby-11 line-through'
                    : 'text-n-slate-11'
                "
              >
                {{ event.summary }}
              </p>
              <p
                class="text-xs"
                :class="
                  isCancelledEvent(event) ? 'text-n-ruby-11' : 'text-n-slate-11'
                "
              >
                {{ formatEventWhen(event.start, locale) }}
                ·
                {{
                  isCancelledEvent(event)
                    ? $t('CONVERSATION_SIDEBAR.CALENDAR.DELETED')
                    : $t('CONVERSATION_SIDEBAR.CALENDAR.PAST_BADGE')
                }}
              </p>
              <p
                v-if="isCancelledEvent(event) && event.deleted_note"
                class="text-xs text-n-ruby-11 truncate"
              >
                {{ event.deleted_note }}
              </p>
            </button>
          </li>
        </ul>
      </section>
    </template>
    <p
      v-if="contactView && !conversationId"
      class="mt-2 text-xs text-n-slate-11"
    >
      {{ $t('CONTACTS_LAYOUT.DETAILS.NO_CONVERSATION') }}
    </p>
    <EventModal ref="modalRef" :connections="connections" @saved="onSaved" />
  </div>
</template>
