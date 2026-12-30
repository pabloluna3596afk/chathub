<script setup>
import { nextTick, computed, onUnmounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import InvitationEditor from 'dashboard/components-next/calendar/InvitationEditor.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import EventNoticePreview from './EventNoticePreview.vue';
import { bubbleFromTemplate } from 'dashboard/components-next/whatsapp/bubbleFromTemplate';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import googleMeetIcon from 'dashboard/assets/images/integrations/google-meet.svg';
import EventDetails from './EventDetails.vue';
import EventActivity from './EventActivity.vue';
import EventTimeFields from './EventTimeFields.vue';
import EventBookingPicker from './EventBookingPicker.vue';
import CalendarAPI from 'dashboard/api/integrations/calendar';
import {
  calendarEventStyle,
  isCancelledEvent,
} from 'dashboard/helper/appointmentStatus';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';
import ContactAPI from 'dashboard/api/contacts';
import CreateNewContactDialog from 'dashboard/components-next/Contacts/ContactsForm/CreateNewContactDialog.vue';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import { SLOT_MINUTES, addMinutesToTime } from 'dashboard/helper/calendarTime';

import {
  invitationValues,
  renderInvitationHtml,
  unknownTokens,
  MAX_INVITATION_LENGTH,
} from 'dashboard/helper/invitationText';
import {
  calendarDisplayName,
  connectionDisplayName,
} from 'dashboard/helper/calendarLabels';

const props = defineProps({
  connections: {
    type: Array,
    default: () => [],
  },
});

const emit = defineEmits(['saved']);
const invitationEditorRef = ref(null);
const viewing = ref(false);
const newConversation = ref(false);

const { dateAndTimeParts, rangeFromStartEnd } = useCalendarTime();

const { t, locale } = useI18n();
const currentUser = useMapGetter('getCurrentUser');
const { currentAccount } = useAccount();
const calendarRequest = useAbortableRequest();
const contactRequest = useAbortableRequest();
const conversationRequest = useAbortableRequest();
const invitationRequest = useAbortableRequest();
const templateRequest = useAbortableRequest();
const recipientRequest = useAbortableRequest();
const googleEmails = ref([]);
const recipientError = ref(false);
const confirmationTemplate = ref(null);
const noticeMode = ref('template');
const previewMode = ref('template');
const noticeAvailable = ref(false);
const noticeUnavailableReason = ref('');
const templateError = ref(false);
const messagePreviewRef = ref(null);
const lockRequest = useAbortableRequest();
const calendars = ref([]);
const calendarChoices = ref([]);
const calendarChoiceErrors = ref([]);
const calendarLoadFailed = ref(false);
const loadingCalendars = calendarRequest.isPending;
const isOpen = ref(false);

const dialogRef = ref(null);
const saving = ref(false);
const moreOptions = ref(false);
const bookingEnabled = ref(false);
const bookingCatalogBlocked = ref(true);
const bookingSelection = ref(null);
const bookingServiceId = ref('');
const bookingKey = ref(0);
const bookingRequestKey = ref('');
const bookingError = ref('');
const deleting = ref(false);
const confirmingDelete = ref(false);
const cancelDialogRef = ref(null);
const cancellationLockHeld = ref(false);
const deleteNote = ref('');
const readOnly = ref(false);
const lockHolder = ref('');
const isCreate = ref(true);
const eventId = ref(null);
const etag = ref('');
const connectionId = ref('');
const calendarId = ref('');
const summary = ref('');
const appointmentStatus = ref('confirmed');
const statusOptions = computed(() =>
  [
    'confirmed',
    'pending_confirmation',
    ...(appointmentStatus.value === 'none' ? ['none'] : []),
  ].map(value => ({
    value,
    label: t(`SIDEBAR.CALENDAR_PAGE.STATUS.${value.toUpperCase()}`),
  }))
);
const date = ref('');
const availabilityDate = ref('');
const time = ref('09:00');
const endTime = ref('09:30');
const tabIndex = ref(0);
const includeMeet = ref(false);
const sendGoogleInvitation = ref(false);
const sendWhatsappTemplate = ref(false);
const contactId = ref(null);
const contactLabel = ref('');
const contactThumbnail = ref('');
const contactQuery = ref('');
const store = useStore();
const newContactDialog = ref(null);
const showNewContactDialog = ref(false);
const contactResults = ref([]);
const focusContactSearch = ref(false);
const conversationId = ref('');
const isDeleted = ref(false);
const activities = ref([]);
const existingMeet = ref(false);
const contactEmail = ref('');
const contactPhone = ref(null);
const cancellationPhone = ref('');
const inviteEmail = ref('');
const saveEmailOnContact = ref(true);
// The invitation the customer reads: the account's text (settings) unless this appointment has its own. `invitationOwn`
// is set once the agent writes one (or the appointment already had it): only then is it sent with the appointment.
const invitationAccount = ref({ template: '', location: '' });
const invitationLoadFailed = ref(false);
const invitationText = ref('');
const showInvitationPreview = ref(false);
const invitationExpanded = ref(false);
const invitationOwn = ref(false);
const invitationSaved = ref(false);
const meetLink = ref('');
let heartbeatTimer = null;

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

const resolveConversationId = (event, defaults) => {
  if (event?.conversation?.id) return String(event.conversation.id);
  if (defaults.conversationId) return String(defaults.conversationId);
  return '';
};

const calendarOptions = computed(() =>
  calendarChoices.value.map(item => ({
    value: `${item.connection.id}:${item.id}`,
    label: `${calendarDisplayName(item, t)} · ${item.connection.email || connectionDisplayName(item.connection, t)}`,
    group: String(item.connection.id),
  }))
);
const calendarGroups = computed(() =>
  props.connections.map(item => ({
    key: String(item.id),
    label: connectionDisplayName(item, t),
    emptyState: calendarChoiceErrors.value.includes(String(item.id))
      ? t('SIDEBAR.CALENDAR_PAGE.MODAL.CALENDAR_LOAD_ERROR')
      : '',
  }))
);
const selectedChoice = computed(
  () => `${connectionId.value}:${calendarId.value}`
);
const calendarLabel = computed(
  () =>
    calendarOptions.value.find(item => item.value === selectedChoice.value)
      ?.label ||
    (calendarRequest.isPending.value
      ? t('APPOINTMENTS_SETUP.LOADING')
      : t('SIDEBAR.CALENDAR_PAGE.UNNAMED_CALENDAR'))
);
const selectCalendar = value => {
  const choice = calendarChoices.value.find(
    item => `${item.connection.id}:${item.id}` === value
  );
  if (!choice) return;
  connectionId.value = String(choice.connection.id);
  calendarId.value = choice.id;
};

const loadCalendars = async () => {
  calendarRequest.abort();
  calendars.value = [];
  calendarLoadFailed.value = false;
  if (!isOpen.value || !connectionId.value) return;
  const pickerConnections = isCreate.value
    ? props.connections
    : [
        {
          ...props.connections.find(
            item => String(item.id) === connectionId.value
          ),
          id: connectionId.value,
        },
      ];
  try {
    const responses = await calendarRequest.run(signal =>
      Promise.allSettled(
        pickerConnections.map(async connection => {
          const { data } = await CalendarAPI.getCalendars(
            String(connection.id),
            { signal }
          );
          return (data.payload || [])
            .filter(item => item.enabled !== false)
            .map(item => ({ ...item, connection }));
        })
      )
    );
    if (!responses) return;
    calendarChoiceErrors.value = pickerConnections
      .filter((item, index) => responses[index].status === 'rejected')
      .map(item => String(item.id));
    const activeResponse =
      responses[
        pickerConnections.findIndex(
          item => String(item.id) === connectionId.value
        )
      ];
    if (activeResponse.status === 'rejected') throw activeResponse.reason;
    calendarChoices.value = responses
      .filter(response => response.status === 'fulfilled')
      .flatMap(response => response.value);
    calendars.value = calendarChoices.value
      .filter(item => String(item.connection.id) === connectionId.value)
      .map(({ connection, ...item }) => item);
    if (
      isCreate.value &&
      !calendars.value.some(item => item.id === calendarId.value)
    ) {
      calendarId.value = calendars.value[0]?.id || '';
    }
  } catch {
    calendarLoadFailed.value = true;
  }
};

const cancelSearches = () => {
  contactRequest.abort();
  conversationRequest.abort();
  contactResults.value = [];
};

watch(
  connectionId,
  () => {
    cancelSearches();
    if (isCreate.value) calendarId.value = '';
    loadCalendars();
  },
  { flush: 'sync' }
);

const endContext = () => {
  isOpen.value = false;
  calendarRequest.abort();
  invitationRequest.abort();
  templateRequest.abort();
  recipientRequest.abort();
  showInvitationPreview.value = false;
  invitationExpanded.value = false;
  lockRequest.abort();
  cancelSearches();
};

const modalTabs = computed(() => [
  { label: t('SIDEBAR.CALENDAR_PAGE.MODAL.TAB_EVENT'), value: 'event' },
  {
    label: t('SIDEBAR.CALENDAR_PAGE.MODAL.TAB_ACTIVITY'),
    value: 'activity',
    count: activities.value.length,
  },
]);

const showEventTab = computed(() => isCreate.value || tabIndex.value === 0);

const hasContactEmail = computed(() => Boolean(contactEmail.value));

const attendeeEmail = computed(() => {
  if (contactEmail.value) return contactEmail.value;
  const typed = inviteEmail.value.trim();
  return EMAIL_PATTERN.test(typed) ? typed : '';
});

const title = computed(() => {
  if (isCreate.value) return t('SIDEBAR.CALENDAR_PAGE.MODAL.CREATE_TITLE');
  if (viewing.value)
    return summary.value || t('CALENDAR_INVITATION.MODAL.VIEW_TITLE');
  return t('SIDEBAR.CALENDAR_PAGE.MODAL.EDIT_TITLE');
});

const originalRange = ref({});
const originalEvent = ref(null);
const noticeContactId = computed(() =>
  confirmingDelete.value ? originalEvent.value?.contact?.id : contactId.value
);
const noticeContactPhone = computed(() =>
  confirmingDelete.value
    ? cancellationPhone.value || originalEvent.value?.contact?.phone_number
    : contactPhone.value
);
const currentRange = computed(() =>
  rangeFromStartEnd(date.value, time.value, endTime.value, originalRange.value)
);
const timeChanged = computed(
  () =>
    !isCreate.value &&
    Boolean(originalRange.value.start && currentRange.value.start) &&
    (new Date(currentRange.value.start).getTime() !==
      new Date(originalRange.value.start).getTime() ||
      new Date(currentRange.value.end).getTime() !==
        new Date(originalRange.value.end).getTime())
);
const googleInvitationEnabled = computed(
  () => googleEmails.value.length > 0 || sendGoogleInvitation.value
);
watch(googleInvitationEnabled, active => {
  if (!active) includeMeet.value = false;
});
const invalidRange = computed(() =>
  Boolean(
    date.value &&
      time.value &&
      endTime.value &&
      (!currentRange.value.start ||
        !currentRange.value.end ||
        new Date(currentRange.value.end) <= new Date(currentRange.value.start))
  )
);

const onTabChanged = tab => {
  tabIndex.value = modalTabs.value.findIndex(item => item.value === tab.value);
};

const applyBookingSelection = selection => {
  bookingSelection.value = selection;
  if (!selection) return;
  const first = dateAndTimeParts(selection.start);
  const last = dateAndTimeParts(selection.end);
  date.value = first.date;
  time.value = first.time;
  endTime.value = last.time;
  if (selection.connection_id)
    connectionId.value = String(selection.connection_id);
  if (selection.calendar_id) calendarId.value = selection.calendar_id;
  if (isCreate.value && selection.summary) summary.value = selection.summary;
};

const onStartTimeInput = value => {
  time.value = value;
  const booking = bookingSelection.value || originalEvent.value;
  if (booking?.calendar_service_id) {
    const duration = (new Date(booking.end) - new Date(booking.start)) / 60000;
    endTime.value = addMinutesToTime(value, duration);
  } else if (!endTime.value || endTime.value <= value) {
    endTime.value = addMinutesToTime(value, SLOT_MINUTES);
  }
};

const missingFields = computed(() => {
  if (!isCreate.value || !bookingEnabled.value) return [];
  return [
    !contactId.value && t('APPOINTMENTS_SETUP.CLIENT'),
    !bookingServiceId.value && t('APPOINTMENTS_SETUP.SERVICE'),
    !bookingSelection.value && t('APPOINTMENTS_SETUP.TIME'),
  ].filter(Boolean);
});

const confirmDisabled = computed(
  () =>
    viewing.value ||
    missingFields.value.length > 0 ||
    readOnly.value ||
    loadingCalendars.value ||
    templateRequest.isPending.value ||
    recipientRequest.isPending.value ||
    recipientError.value ||
    calendarLoadFailed.value ||
    saving.value ||
    bookingCatalogBlocked.value ||
    (invitationOwn.value &&
      (unknownTokens(invitationText.value).length > 0 ||
        invitationText.value.length > MAX_INVITATION_LENGTH)) ||
    !summary.value.trim() ||
    (!bookingEnabled.value && (!connectionId.value || !calendarId.value)) ||
    !date.value ||
    !time.value ||
    !endTime.value ||
    invalidRange.value ||
    (bookingEnabled.value &&
      !bookingSelection.value &&
      (isCreate.value || !moreOptions.value))
);

const invitationShown = computed(() =>
  invitationOwn.value ? invitationText.value : invitationAccount.value.template
);
const invitationPreview = computed(() =>
  renderInvitationHtml(
    invitationShown.value,
    invitationValues({
      contactName: contactLabel.value,
      contactEmail: contactEmail.value,
      contactPhone: contactPhone.value,
      agentName: currentUser.value?.name,
      accountName: currentAccount.value?.name,
      date: date.value,
      time: time.value,
      summary: summary.value.trim(),
      location: invitationAccount.value.location,
      meetLink: meetLink.value,
      conversationId: conversationId.value,
      locale: locale.value,
    })
  )
);
const openMessagePreview = async () => {
  if (!noticeContactId.value) return;
  showInvitationPreview.value = true;
  await nextTick();
  messagePreviewRef.value?.open();
};
const openInvitationEditor = async () => {
  invitationExpanded.value = true;
  await nextTick();
  invitationEditorRef.value?.open();
};
const onInvitationInput = value => {
  invitationText.value = value;
  invitationOwn.value = true;
};
const whatsappPreview = computed(() => {
  if (!confirmationTemplate.value) return null;
  const saved = confirmingDelete.value ? originalEvent.value : null;
  const parts = saved ? dateAndTimeParts(saved.start) : null;
  const [year, month, day] = (parts?.date || date.value).split('-');
  return bubbleFromTemplate(confirmationTemplate.value, {
    nombre: saved ? saved.contact?.name : contactLabel.value,
    cita: saved ? saved.summary : summary.value,
    fecha:
      confirmationTemplate.value.language === 'en'
        ? `${month}/${day}/${year}`
        : `${day}/${month}/${year}`,
    hora: parts?.time || time.value,
  });
});
const noticeReason = computed(() => {
  if (confirmingDelete.value || appointmentStatus.value === 'cancelled')
    return 'cancellation';
  if (timeChanged.value) return 'reschedule';
  return 'confirmation';
});
const statusSendsNotice = computed(
  () =>
    isCreate.value ||
    confirmingDelete.value ||
    timeChanged.value ||
    ['pending_confirmation', 'cancelled'].includes(appointmentStatus.value)
);
const googleOffReason = computed(() => {
  if (googleEmails.value.length) return '';
  if (!contactId.value) return t('CALENDAR_INVITATION.MODAL.NO_CONTACT');
  if (!attendeeEmail.value) return t('SIDEBAR.CALENDAR_PAGE.MODAL.NO_EMAIL');
  return '';
});
watch(googleOffReason, reason => {
  if (reason) {
    sendGoogleInvitation.value = false;
    if (!existingMeet.value) includeMeet.value = false;
  }
});
const googlePreviewOffReason = computed(
  () => googleOffReason.value || t('CALENDAR_INVITATION.MODAL.GOOGLE_OFF')
);
const googleWillSend = computed(
  () => googleInvitationEnabled.value && !googleOffReason.value
);
const noticeBlocker = computed(() => {
  if (originalEvent.value?.read_only) return t('CALENDAR_SETTINGS.READ_ONLY');
  if (readOnly.value)
    return isDeleted.value
      ? t('SIDEBAR.CALENDAR_PAGE.MODAL.DELETED_BANNER')
      : t('SIDEBAR.CALENDAR_PAGE.MODAL.LOCKED', { name: lockHolder.value });
  if (!noticeContactId.value) return t('CALENDAR_INVITATION.MODAL.NO_CONTACT');
  if (!noticeContactPhone.value)
    return t('CALENDAR_INVITATION.MODAL.NO_NUMBER');
  if (!isCreate.value && !statusSendsNotice.value)
    return t('CALENDAR_INVITATION.MODAL.BLOCKED_STATUS');
  if (
    confirmingDelete.value &&
    new Date(originalEvent.value.start).getTime() <= Date.now()
  )
    return t('CALENDAR_INVITATION.MODAL.CANCELLATION_PAST');
  if (templateRequest.isPending.value)
    return t('CALENDAR_INVITATION.MODAL.CHECKING_WHATSAPP');
  if (templateError.value) return t('CALENDAR_INVITATION.MODAL.TEMPLATE_ERROR');
  if (noticeUnavailableReason.value)
    return t(
      `CALENDAR_INVITATION.MODAL.BLOCKED.${noticeUnavailableReason.value}`
    );
  return noticeAvailable.value
    ? ''
    : t('CALENDAR_INVITATION.MODAL.TEMPLATE_REQUIRED');
});
const noticeLabel = computed(() =>
  sendWhatsappTemplate.value &&
  noticeMode.value === 'template' &&
  !noticeBlocker.value
    ? t('CALENDAR_INVITATION.MODAL.TEMPLATE_MODE', {
        name: confirmationTemplate.value?.name || '',
      })
    : ''
);
const whatsappOffReason = computed(
  () => noticeBlocker.value || t('CALENDAR_INVITATION.MODAL.WHATSAPP_OFF')
);
const whatsappWillSend = computed(
  () =>
    sendWhatsappTemplate.value &&
    statusSendsNotice.value &&
    !noticeBlocker.value
);
const effectiveAppointmentStatus = computed(() => {
  if (isCreate.value) {
    return whatsappWillSend.value || googleWillSend.value
      ? 'pending_confirmation'
      : 'confirmed';
  }
  return appointmentStatus.value;
});
const creationStatusLabel = computed(() =>
  effectiveAppointmentStatus.value === 'confirmed'
    ? t('CALENDAR_INVITATION.MODAL.CREATED_CONFIRMED')
    : t('CALENDAR_INVITATION.MODAL.CREATED_PENDING')
);
const selectedAppointmentStatus = computed(() =>
  confirmingDelete.value || isDeleted.value
    ? 'cancelled'
    : effectiveAppointmentStatus.value
);
const onWhatsappToggle = value => {
  if (value && noticeBlocker.value) {
    useAlert(noticeBlocker.value);
    return;
  }
  sendWhatsappTemplate.value = value;
};
watch(appointmentStatus, () => {
  if (!isCreate.value && !statusSendsNotice.value)
    sendWhatsappTemplate.value = false;
});
watch(confirmingDelete, () => {
  sendWhatsappTemplate.value = false;
  cancellationPhone.value = '';
});
watch([noticeContactId, isOpen, noticeReason], async ([id, opened, reason]) => {
  templateRequest.abort();
  confirmationTemplate.value = null;
  noticeAvailable.value = false;
  noticeUnavailableReason.value = '';
  templateError.value = false;
  newConversation.value = false;
  noticeMode.value = 'template';
  previewMode.value = 'template';
  if (!opened || !id) return;
  try {
    const response = await templateRequest.run(signal =>
      CalendarAPI.getConfirmationTemplate(undefined, {
        signal,
        reason,
        contactId: id,
      })
    );
    if (response) {
      if (response.data.contact) {
        if (confirmingDelete.value) {
          cancellationPhone.value = response.data.contact.phone_number || '';
        } else {
          contactEmail.value = response.data.contact.email || '';
          contactPhone.value = response.data.contact.phone_number || '';
        }
      }
      newConversation.value = response.data.new_conversation === true;
      confirmationTemplate.value =
        response.data.preview_template || response.data.template;
      noticeMode.value = response.data.mode || 'template';
      previewMode.value =
        response.data.preview_source === 'canonical'
          ? 'free'
          : noticeMode.value;
      noticeUnavailableReason.value = response.data.unavailable_reason || '';
      noticeAvailable.value =
        response.data.available !== false && Boolean(response.data.template);
      if (!noticeAvailable.value) sendWhatsappTemplate.value = false;
    }
  } catch {
    templateError.value = true;
    sendWhatsappTemplate.value = false;
  }
});
const useAccountInvitation = () => {
  invitationText.value = '';
  invitationOwn.value = false;
};

// Only a text written for this appointment travels; nothing means the account's text (which follows a new time).
// Dropping a text it already had sends it empty, which clears it.
const invitationPayload = () => {
  if (invitationOwn.value) return { description: invitationText.value.trim() };
  return invitationSaved.value ? { description: '' } : {};
};

const payload = () => {
  const range = currentRange.value;
  return {
    connection_id: connectionId.value,
    calendar_id: calendarId.value,
    ...(isCreate.value && bookingSelection.value?.calendar_service_id
      ? {
          calendar_service_id: bookingSelection.value.calendar_service_id,
          ...(bookingSelection.value.calendar_resource_id
            ? {
                calendar_resource_id:
                  bookingSelection.value.calendar_resource_id,
              }
            : {}),
          ...(bookingSelection.value.calendar_place_id
            ? { calendar_place_id: bookingSelection.value.calendar_place_id }
            : {}),
          idempotency_key: bookingRequestKey.value,
        }
      : {}),
    summary: summary.value.trim(),
    appointment_status: effectiveAppointmentStatus.value,
    start: range.start,
    end: range.end,
    etag: etag.value,
    contact_id: contactId.value,
    conversation_id: conversationId.value || undefined,
    include_meet:
      googleInvitationEnabled.value && includeMeet.value && !existingMeet.value,
    send_whatsapp_template: whatsappWillSend.value,
    send_google_invitation: sendGoogleInvitation.value,
    attendee_email:
      sendGoogleInvitation.value && !googleEmails.value.length
        ? attendeeEmail.value || undefined
        : undefined,
    ...invitationPayload(),
  };
};

const stopHeartbeat = () => {
  if (heartbeatTimer) {
    clearInterval(heartbeatTimer);
    heartbeatTimer = null;
  }
};

const releaseLock = async () => {
  endContext();
  stopHeartbeat();
  if (
    isCreate.value ||
    !eventId.value ||
    readOnly.value ||
    (viewing.value && !cancellationLockHeld.value)
  )
    return;
  try {
    await CalendarAPI.unlockEvent(eventId.value, {
      connection_id: connectionId.value,
      calendar_id: calendarId.value,
    });
  } catch {
    // lock TTL covers abandoned edits
  } finally {
    cancellationLockHeld.value = false;
  }
};

const startHeartbeat = () => {
  stopHeartbeat();
  heartbeatTimer = setInterval(async () => {
    if (!eventId.value) return;
    try {
      await CalendarAPI.lockEvent(eventId.value, {
        connection_id: connectionId.value,
        heartbeat: true,
        calendar_id: calendarId.value,
      });
    } catch {
      // ignore; save still uses etag
    }
  }, 60000);
};

const applyEvent = (event, defaults) => {
  googleEmails.value = [];
  recipientError.value = false;
  originalEvent.value = event || null;
  originalRange.value =
    event && !event.all_day ? { start: event.start, end: event.end } : {};
  isCreate.value = !event;
  moreOptions.value = false;
  showNewContactDialog.value = false;
  bookingEnabled.value = false;
  bookingCatalogBlocked.value = true;
  bookingSelection.value = null;
  bookingServiceId.value = '';
  bookingKey.value += 1;
  bookingRequestKey.value = crypto.randomUUID();
  bookingError.value = '';
  eventId.value = event?.id || null;
  etag.value = event?.etag || '';
  connectionId.value = String(
    event?.connection_id ||
      defaults.connectionId ||
      props.connections[0]?.id ||
      ''
  );
  calendarId.value = event?.calendar_id || defaults.calendarId || '';
  summary.value = event?.summary || '';
  const parts = dateAndTimeParts(event?.start || defaults.start);
  date.value = parts.date;
  time.value = parts.time;
  endTime.value = event
    ? dateAndTimeParts(event.end).time
    : addMinutesToTime(parts.time, defaults.duration || SLOT_MINUTES);
  includeMeet.value = Boolean(event?.meet_link);
  sendGoogleInvitation.value = false;
  existingMeet.value = Boolean(event?.meet_link);
  meetLink.value = event?.meet_link || '';
  invitationText.value = event?.invitation_text || '';
  showInvitationPreview.value = false;
  invitationExpanded.value = false;
  invitationOwn.value = Boolean(event?.invitation_text);
  invitationSaved.value = Boolean(event?.invitation_text);
  contactId.value = event?.contact?.id || defaults.contactId || null;
  contactLabel.value = event?.contact?.name || defaults.contactName || '';
  contactThumbnail.value =
    event?.contact?.thumbnail || defaults.contactThumbnail || '';
  contactQuery.value = contactLabel.value;
  focusContactSearch.value = false;
  conversationId.value = resolveConversationId(event, defaults);
  sendWhatsappTemplate.value = !event && defaults.sendToContact === true;
  appointmentStatus.value =
    (event?.appointment_status === 'rescheduled'
      ? 'pending_confirmation'
      : event?.appointment_status) ||
    (sendWhatsappTemplate.value ? 'pending_confirmation' : 'confirmed');
  contactEmail.value = event?.contact?.email || defaults.contactEmail || '';
  contactPhone.value =
    event?.contact?.phone_number ?? defaults.contactPhoneNumber ?? null;
  inviteEmail.value = contactEmail.value;
  saveEmailOnContact.value = !contactEmail.value;
  activities.value = event?.activities || [];
  isDeleted.value = isCancelledEvent(event);
  deleteNote.value = event?.deleted_note || '';
  confirmingDelete.value = false;
  cancellationLockHeld.value = false;
  readOnly.value = isDeleted.value || event?.read_only === true;
  lockHolder.value = event?.deleted_by?.name || '';
  tabIndex.value = isDeleted.value ? 1 : 0;
};

const acquireLock = async () => {
  if (isCreate.value || !eventId.value || readOnly.value) return false;
  try {
    const acquired = await lockRequest.run(async signal => {
      await CalendarAPI.lockEvent(
        eventId.value,
        {
          connection_id: connectionId.value,
          calendar_id: calendarId.value,
        },
        { signal }
      );
      return true;
    });
    if (!acquired) return false;
    startHeartbeat();
    return true;
  } catch (error) {
    if (error.response?.status === 423) {
      readOnly.value = true;
      lockHolder.value = error.response?.data?.payload?.name || '';
      useAlert(
        error.response?.data?.error ||
          t('SIDEBAR.CALENDAR_PAGE.MODAL.LOCKED', { name: lockHolder.value })
      );
      return false;
    }
    readOnly.value = true;
    useAlert(t('SIDEBAR.CALENDAR_PAGE.MODAL.LOCK_ERROR'));
    return false;
  }
};

const loadInvitation = async () => {
  invitationLoadFailed.value = false;
  try {
    const response = await invitationRequest.run(signal =>
      CalendarAPI.getInvitation({ signal })
    );
    if (!response) return;
    const { data } = response;
    invitationAccount.value = {
      template: data.template || data.default_template || '',
      location: data.location || '',
    };
  } catch {
    invitationLoadFailed.value = true;
    invitationAccount.value = { template: '', location: '' };
  }
};

const loadRecipients = async () => {
  recipientError.value = false;
  try {
    const response = await recipientRequest.run(signal =>
      CalendarAPI.getEventInvitation(
        eventId.value,
        {
          connection_id: connectionId.value,
          calendar_id: calendarId.value,
        },
        { signal }
      )
    );
    if (response) googleEmails.value = response.data.payload.emails;
  } catch {
    recipientError.value = true;
  }
};

const open = async ({ event = null, defaults = {}, mode = 'view' } = {}) => {
  endContext();
  stopHeartbeat();
  applyEvent(event, defaults);
  viewing.value = Boolean(event) && mode !== 'edit';
  isOpen.value = true;
  loadCalendars();
  loadInvitation();
  if (defaults.dateKey) {
    date.value = defaults.dateKey;
    time.value = `${String(defaults.hours ?? 9).padStart(2, '0')}:${String(defaults.minutes ?? 0).padStart(2, '0')}`;
    endTime.value = addMinutesToTime(time.value, SLOT_MINUTES);
  }
  if (defaults.startIso) {
    const parts = dateAndTimeParts(defaults.startIso);
    date.value = parts.date;
    time.value = parts.time;
    endTime.value = addMinutesToTime(parts.time, SLOT_MINUTES);
  }
  availabilityDate.value = date.value;
  dialogRef.value?.open();
  if (!viewing.value && !isCreate.value) {
    await acquireLock();
    await loadRecipients();
  }
};

const startEditing = async () => {
  const acquired = await acquireLock();
  if (acquired) {
    viewing.value = false;
    await loadRecipients();
  }
};

const close = async () => {
  await releaseLock();
  dialogRef.value?.close();
};

const onSearchContacts = async query => {
  cancelSearches();
  contactQuery.value = query;
  if (contactId.value) focusContactSearch.value = true;
  if (contactId.value || query !== contactLabel.value) {
    contactId.value = null;
    contactLabel.value = '';
    contactEmail.value = '';
    contactPhone.value = null;
    inviteEmail.value = '';
    saveEmailOnContact.value = true;
    includeMeet.value = false;
    sendGoogleInvitation.value = false;
    sendWhatsappTemplate.value = false;
    conversationId.value = '';
  }
  if (query.trim().length < 2) return;
  try {
    const response = await contactRequest.run(signal =>
      ContactAPI.search(query.trim(), 1, 'name', '', { signal })
    );
    if (!response) return;
    contactResults.value = response.data.payload || [];
  } catch {
    useAlert(t('SIDEBAR.CALENDAR_PAGE.LOAD_ERROR'));
  }
};

const selectContact = contact => {
  focusContactSearch.value = false;
  includeMeet.value = false;
  sendGoogleInvitation.value = false;
  sendWhatsappTemplate.value = false;
  cancelSearches();
  conversationId.value = '';
  contactId.value = contact.id;
  contactLabel.value = contact.name;
  contactThumbnail.value = contact.thumbnail || '';
  contactQuery.value = contact.name;
  contactEmail.value = contact.email || '';
  contactPhone.value = contact.phone_number || '';
  inviteEmail.value = contact.email || '';
  saveEmailOnContact.value = !contact.email;
  contactResults.value = [];
};

const openNewContact = async () => {
  showNewContactDialog.value = true;
  await nextTick();
  newContactDialog.value.dialogRef.open();
};

const createContact = async contact => {
  try {
    const created = await store.dispatch('contacts/create', contact);
    selectContact(created);
    newContactDialog.value.onSuccess();
  } catch {
    useAlert(
      t('CONTACTS_LAYOUT.HEADER.ACTIONS.CONTACT_CREATION.ERROR_MESSAGE')
    );
  }
};

const persistContactEmail = async () => {
  if (
    !contactId.value ||
    contactEmail.value ||
    !saveEmailOnContact.value ||
    !attendeeEmail.value
  ) {
    return;
  }
  await ContactAPI.update(contactId.value, { email: attendeeEmail.value });
  contactEmail.value = attendeeEmail.value;
};

const save = async () => {
  if (confirmDisabled.value) return;
  saving.value = true;
  bookingError.value = '';
  try {
    await persistContactEmail();
    let savedEvent = null;
    if (isCreate.value) {
      const { data } = await CalendarAPI.createEvent(payload());
      savedEvent = data.payload;
      useAlert(t('SIDEBAR.CALENDAR_PAGE.MODAL.CREATE_SUCCESS'));
    } else {
      const { data } = await CalendarAPI.updateEvent(eventId.value, payload());
      savedEvent = data.payload;
      useAlert(t('SIDEBAR.CALENDAR_PAGE.MODAL.UPDATE_SUCCESS'));
    }
    emit('saved', savedEvent);
    await close();
  } catch (error) {
    bookingError.value =
      error.response?.data?.error ||
      t('SIDEBAR.CALENDAR_PAGE.MODAL.SAVE_ERROR');
  } finally {
    saving.value = false;
  }
};

const requestCancellation = async () => {
  if (isCreate.value || readOnly.value) return;
  confirmingDelete.value = true;
  await nextTick();
  cancelDialogRef.value?.open();
};

const remove = async () => {
  if (isCreate.value || readOnly.value || deleting.value) return;
  deleting.value = true;
  try {
    if (viewing.value) {
      cancellationLockHeld.value = await acquireLock();
      if (!cancellationLockHeld.value) return;
    }
    const { data } = await CalendarAPI.deleteEvent(eventId.value, {
      connection_id: connectionId.value,
      calendar_id: calendarId.value,
      etag: etag.value,
      note: t('SIDEBAR.CALENDAR_PAGE.MODAL.DELETE'),
      send_whatsapp_template: whatsappWillSend.value,
    });
    useAlert(t('SIDEBAR.CALENDAR_PAGE.MODAL.DELETE_SUCCESS'));
    emit('saved', {
      ...(data?.payload || { id: eventId.value }),
      deleted: true,
    });
    confirmingDelete.value = false;
    cancelDialogRef.value?.close();
    await close();
  } catch (error) {
    useAlert(
      error.response?.data?.error ||
        t('SIDEBAR.CALENDAR_PAGE.MODAL.DELETE_ERROR')
    );
  } finally {
    deleting.value = false;
  }
};

onUnmounted(() => {
  endContext();
  stopHeartbeat();
});

defineExpose({ open, close });
</script>

<template>
  <Dialog
    ref="dialogRef"
    compact
    type="edit"
    width="calendar"
    position="top"
    body-scroll
    :title="title"
    :is-loading="saving"
    :disable-confirm-button="confirmDisabled"
    :confirm-button-label="$t('SIDEBAR.CALENDAR_PAGE.MODAL.SAVE')"
    :show-confirm-button="
      !viewing && !readOnly && showEventTab && !confirmingDelete
    "
    @confirm="save"
    @close="releaseLock"
  >
    <div class="flex flex-col gap-3">
      <p
        v-if="isDeleted"
        class="flex flex-wrap items-center gap-2 bg-n-ruby-3 px-3 py-2 text-sm text-n-ruby-11"
      >
        <Icon icon="i-lucide-circle-alert" class="size-4 shrink-0" />
        <span class="font-medium">
          {{ $t('SIDEBAR.CALENDAR_PAGE.DELETED') }}
        </span>
        <span v-if="lockHolder" class="block text-xs mt-0.5">
          {{
            $t('SIDEBAR.CALENDAR_PAGE.MODAL.DELETED_BY', { name: lockHolder })
          }}
        </span>
        <span v-if="deleteNote" class="block text-xs mt-0.5">
          {{ deleteNote }}
        </span>
      </p>
      <p
        v-else-if="readOnly"
        class="flex items-center gap-2 bg-n-amber-3 px-3 py-2 text-sm text-n-amber-11"
      >
        <Icon icon="i-lucide-lock" class="size-4 shrink-0" />
        {{
          originalEvent?.read_only
            ? $t('CALENDAR_SETTINGS.READ_ONLY')
            : $t('SIDEBAR.CALENDAR_PAGE.MODAL.LOCKED', { name: lockHolder })
        }}
      </p>
      <TabBar
        v-if="!isCreate"
        :tabs="modalTabs"
        :initial-active-tab="tabIndex"
        @tab-changed="onTabChanged"
      />
      <template v-if="showEventTab && viewing">
        <EventDetails :event="originalEvent" :calendar-label="calendarLabel" />
      </template>
      <template v-else-if="showEventTab">
        <p
          v-if="bookingError"
          role="alert"
          class="m-0 text-body-main text-n-ruby-11"
        >
          {{ bookingError }}
        </p>
        <div
          v-if="isCreate || moreOptions || !bookingEnabled"
          class="flex flex-col gap-1.5"
        >
          <span class="text-body-main text-n-slate-11">{{
            $t('APPOINTMENTS_SETUP.CLIENT')
          }}</span>
          <div
            class="flex min-h-8 min-w-0 items-center rounded-md border border-n-weak px-3 focus-within:ring-1 focus-within:ring-n-brand"
            data-testid="appointment-contact"
            :aria-invalid="false"
          >
            <div
              v-if="contactId"
              class="flex w-full min-w-0 items-center justify-between gap-2"
            >
              <Avatar
                :name="contactLabel"
                :src="contactThumbnail"
                :size="22"
                rounded-full
              />
              <span
                class="min-w-0 flex-1 truncate text-body-main text-n-slate-12"
                >{{
                  [contactLabel, contactPhone || contactEmail]
                    .filter(Boolean)
                    .join(' · ')
                }}</span
              >
              <Button
                type="button"
                intent="tertiary"
                size="sm"
                icon="i-lucide-x"
                class="!h-[1.875rem] !min-h-0"
                :aria-label="$t('CALENDAR_INVITATION.MODAL.CHANGE_CONTACT')"
                :disabled="readOnly"
                @click="onSearchContacts('')"
              />
            </div>
            <TagInput
              v-else
              :key="isOpen"
              class="min-w-0 flex-1 !border-0 [&_input]:!h-[1.875rem] [&_input]:!py-0 [&_input]:!text-body-main"
              :aria-label="$t('APPOINTMENTS_SETUP.SEARCH_CLIENT')"
              mode="single"
              :focus-on-mount="focusContactSearch"
              :placeholder="$t('APPOINTMENTS_SETUP.SEARCH_CLIENT')"
              :menu-items="
                contactResults.map(contact => ({
                  ...contact,
                  contact,
                  value: contact.id,
                  thumbnail: { name: contact.name, src: contact.thumbnail },
                  label: [contact.name, contact.phone_number || contact.email]
                    .filter(Boolean)
                    .join(' · '),
                  action: 'contact',
                }))
              "
              :show-dropdown="
                Boolean(contactQuery.trim()) &&
                (contactRequest.isPending.value || contactResults.length > 0)
              "
              :is-loading="contactRequest.isPending.value"
              :disabled="readOnly"
              @keydown.esc.stop="contactQuery = ''"
              @input="onSearchContacts"
              @add="selectContact($event.contact)"
            />
          </div>
          <Button
            v-if="
              !contactId &&
              contactQuery.trim().length >= 2 &&
              !contactRequest.isPending.value &&
              !contactResults.length
            "
            type="button"
            intent="link"
            class="self-start"
            :label="
              $t('CONTACTS_LAYOUT.HEADER.ACTIONS.CONTACT_CREATION.ADD_CONTACT')
            "
            :disabled="readOnly || saving"
            @click="openNewContact"
          />
        </div>
        <EventBookingPicker
          :key="bookingKey"
          v-model:date="availabilityDate"
          :event="originalEvent"
          :disabled="readOnly || saving"
          @mode="bookingEnabled = $event"
          @service="bookingServiceId = $event"
          @blocked="bookingCatalogBlocked = $event"
          @selection="applyBookingSelection"
        />

        <div
          v-if="
            moreOptions ||
            (!bookingEnabled &&
              !bookingCatalogBlocked &&
              (!isCreate || calendarOptions.length > 1))
          "
          class="flex flex-col gap-1.5"
        >
          <span class="text-body-main text-n-slate-11">{{
            $t('SIDEBAR.CALENDAR_PAGE.CALENDAR')
          }}</span>
          <span
            v-if="
              !isCreate ||
              (calendarOptions.length === 1 && !calendarChoiceErrors.length)
            "
            class="text-body-main text-n-slate-12"
            data-testid="appointment-calendar-text"
            >{{ calendarLabel }}</span
          >
          <ComboBox
            v-else
            :model-value="selectedChoice"
            :options="calendarOptions"
            :groups="calendarGroups"
            :allow-deselect="false"
            :disabled="readOnly || loadingCalendars || calendarLoadFailed"
            :aria-label="$t('SIDEBAR.CALENDAR_PAGE.CALENDAR')"
            data-testid="appointment-calendar"
            teleport
            @update:model-value="selectCalendar"
          />
        </div>
        <Input
          v-if="moreOptions || (!bookingEnabled && !bookingCatalogBlocked)"
          v-model="summary"
          class="[&>label]:text-body-main [&>label]:font-normal [&>label]:text-n-slate-11"
          :label="$t('SIDEBAR.CALENDAR_PAGE.MODAL.TITLE')"
          :placeholder="$t('SIDEBAR.CALENDAR_PAGE.MODAL.TITLE_PLACEHOLDER')"
          :disabled="readOnly"
        />
        <div v-if="!isCreate" class="flex flex-col gap-1.5">
          <span class="text-body-main text-n-slate-11">{{
            $t('SIDEBAR.CALENDAR_PAGE.MODAL.APPOINTMENT_STATUS')
          }}</span>
          <div
            class="flex flex-wrap gap-2"
            data-testid="appointment-status"
            role="group"
            :aria-label="$t('SIDEBAR.CALENDAR_PAGE.MODAL.APPOINTMENT_STATUS')"
          >
            <button
              v-for="option in statusOptions"
              :key="option.value"
              type="button"
              :data-status="option.value"
              :aria-pressed="selectedAppointmentStatus === option.value"
              :disabled="readOnly"
              class="flex shrink-0 whitespace-nowrap min-h-8 items-center gap-1.5 rounded-md px-2.5 py-1.5 text-xs text-n-slate-12 ring-1 ring-inset focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand disabled:opacity-50"
              :class="
                selectedAppointmentStatus === option.value
                  ? 'ring-n-brand bg-n-alpha-2'
                  : 'ring-n-weak'
              "
              @click="
                option.value === 'cancelled'
                  ? requestCancellation()
                  : (appointmentStatus = option.value)
              "
            >
              <span
                class="size-2 rounded-full"
                :class="
                  calendarEventStyle({ appointment_status: option.value }).dot
                "
                aria-hidden="true"
              />{{ option.label }}
            </button>
          </div>
        </div>

        <p
          v-if="loadingCalendars && moreOptions"
          role="status"
          class="m-0 text-sm text-n-slate-11"
        >
          {{ $t('SIDEBAR.CALENDAR_PAGE.MODAL.LOADING_CALENDARS') }}
        </p>
        <div
          v-else-if="calendarLoadFailed"
          role="alert"
          class="flex items-center gap-2 text-sm text-n-ruby-11"
        >
          <span>{{
            $t('SIDEBAR.CALENDAR_PAGE.MODAL.CALENDAR_LOAD_ERROR')
          }}</span>
          <Button
            type="button"
            sm
            faded
            slate
            :label="$t('SIDEBAR.CALENDAR_PAGE.MODAL.RETRY_CALENDARS')"
            @click="loadCalendars"
          />
        </div>
        <EventTimeFields
          v-if="!bookingEnabled && !bookingCatalogBlocked"
          v-model:date="date"
          v-model:time="time"
          v-model:end-time="endTime"
          :read-only="readOnly"
          :hide-timezone="bookingEnabled"
          :fixed-duration="
            Boolean(
              bookingSelection?.calendar_service_id ||
                originalEvent?.calendar_service_id
            )
          "
          :invalid-range="invalidRange"
          @start-changed="onStartTimeInput"
        />
        <div
          v-if="contactId && !hasContactEmail"
          v-show="moreOptions"
          class="flex flex-col gap-3 rounded-lg border border-n-weak bg-n-alpha-1 p-3 sm:ms-[7.5rem]"
        >
          <p class="m-0 text-sm text-n-amber-11">
            {{ $t('SIDEBAR.CALENDAR_PAGE.MODAL.NO_EMAIL') }}
          </p>
          <Input
            v-model="inviteEmail"
            type="email"
            :label="$t('SIDEBAR.CALENDAR_PAGE.MODAL.INVITE_EMAIL')"
            :placeholder="
              $t('SIDEBAR.CALENDAR_PAGE.MODAL.INVITE_EMAIL_PLACEHOLDER')
            "
            :disabled="readOnly"
          />
          <label class="flex items-center gap-2 text-sm text-n-slate-12">
            <Checkbox v-model="saveEmailOnContact" :disabled="readOnly" />
            {{ $t('SIDEBAR.CALENDAR_PAGE.MODAL.SAVE_EMAIL_ON_CONTACT') }}
          </label>
        </div>
        <div
          class="flex flex-col gap-3"
          :class="{ 'min-h-[6rem] sm:min-h-[5rem]': isCreate }"
          data-testid="appointment-notice-area"
        >
          <div
            v-if="contactId"
            class="flex flex-wrap items-center gap-1.5"
            data-testid="appointment-notices"
          >
            <p
              v-if="googleEmails.length"
              class="m-0 basis-full text-body-main text-n-slate-11"
              data-testid="google-update-recipients"
            >
              {{
                $t('APPOINTMENTS_SETUP.GOOGLE_CHANGE_NOTICE', {
                  emails: googleEmails.join(', '),
                })
              }}
            </p>
            <p
              v-if="recipientError"
              role="alert"
              class="m-0 basis-full text-body-main text-n-ruby-11"
            >
              {{ $t('APPOINTMENTS_SETUP.ERROR') }}
              <Button
                type="button"
                intent="link"
                :label="$t('APPOINTMENTS_SETUP.RETRY')"
                @click="loadRecipients"
              />
            </p>
            <label
              v-if="!googleEmails.length"
              v-show="moreOptions"
              class="basis-full inline-flex items-center gap-2 text-body-main text-n-slate-12"
            >
              <Checkbox
                v-model="sendGoogleInvitation"
                :disabled="
                  readOnly ||
                  Boolean(googleOffReason) ||
                  recipientRequest.isPending.value ||
                  recipientError
                "
                :aria-label="$t('APPOINTMENTS_SETUP.SEND_GOOGLE_INVITATION')"
                data-testid="send-google-invitation"
              />
              {{ $t('APPOINTMENTS_SETUP.SEND_GOOGLE_INVITATION') }}
            </label>
            <label
              class="inline-flex items-center gap-2 text-body-main text-n-slate-12"
            >
              <Checkbox
                :model-value="whatsappWillSend"
                :disabled="readOnly || Boolean(noticeBlocker)"
                :aria-disabled="Boolean(noticeBlocker)"
                :class="{ 'opacity-50': Boolean(noticeBlocker) }"
                :aria-label="$t('CALENDAR_INVITATION.MODAL.WHATSAPP_NOTIFY')"
                data-testid="send-whatsapp-template"
                @update:model-value="onWhatsappToggle"
              />
              {{ $t('CALENDAR_INVITATION.MODAL.WHATSAPP_NOTIFY') }}
            </label>
            <div class="inline-flex items-center gap-3">
              <Button
                type="button"
                intent="link"
                size="sm"
                :label="$t('APPOINTMENTS_SETUP.VIEW_MESSAGE')"
                :disabled="
                  !contactId ||
                  invitationLoadFailed ||
                  templateError ||
                  invitationRequest.isPending.value ||
                  templateRequest.isPending.value
                "
                data-testid="message-preview-toggle"
                @click="openMessagePreview"
              />
            </div>
            <div
              v-if="googleInvitationEnabled && !googleOffReason"
              v-show="moreOptions"
              class="basis-full"
            >
              <label
                class="inline-flex items-center gap-2 text-body-main text-n-slate-12"
                data-testid="google-meet-option"
              >
                <Checkbox
                  v-model="includeMeet"
                  :disabled="readOnly || existingMeet"
                  :aria-label="$t('CALENDAR_INVITATION.MODAL.INCLUDE_MEET')"
                  data-testid="include-google-meet"
                />
                <img :src="googleMeetIcon" alt="Google Meet" class="size-4" />
                {{ $t('CALENDAR_INVITATION.MODAL.INCLUDE_MEET') }}
              </label>
            </div>
          </div>
          <p
            v-if="contactId && noticeBlocker"
            class="m-0 text-xs text-n-slate-11"
            role="status"
          >
            {{ noticeBlocker }}
          </p>
          <p
            v-if="isCreate"
            class="m-0 text-xs text-n-slate-11"
            data-testid="creation-status"
            aria-live="polite"
          >
            {{ creationStatusLabel }}
          </p>
          <p
            v-if="contactId && noticeLabel"
            class="m-0 text-xs text-n-slate-11"
            data-testid="notice-mode"
            aria-live="polite"
          >
            {{ noticeLabel }}
          </p>
          <p
            v-if="sendWhatsappTemplate && newConversation"
            class="m-0 text-xs text-n-slate-11"
            data-testid="new-conversation"
          >
            {{ $t('CALENDAR_INVITATION.MODAL.NEW_CONVERSATION') }}
          </p>
        </div>
        <Button
          type="button"
          intent="link"
          class="self-start"
          :label="$t('APPOINTMENTS_SETUP.MORE')"
          :aria-expanded="moreOptions"
          @click="moreOptions = !moreOptions"
        />
      </template>
      <EventActivity v-else :activities="activities" />
    </div>
    <template #footer>
      <div class="flex w-full flex-wrap items-center justify-end gap-2">
        <p
          v-if="missingFields.length"
          role="status"
          class="m-0 me-auto text-body-main text-n-slate-11"
          data-testid="appointment-missing"
        >
          {{
            $t('APPOINTMENTS_SETUP.MISSING', {
              fields: missingFields.join(', '),
            })
          }}
        </p>
        <Button
          v-if="!isCreate && !readOnly && showEventTab"
          intent="destructive"
          class="me-auto"
          :label="$t('SIDEBAR.CALENDAR_PAGE.MODAL.DELETE')"
          data-testid="cancel-appointment"
          type="button"
          @click="requestCancellation"
        />
        <Button
          intent="secondary"
          :label="
            isCreate ? $t('DIALOG.BUTTONS.CANCEL') : $t('CITAS_SCREEN.CLOSE')
          "
          :disabled="saving || deleting"
          type="button"
          @click="close"
        />
        <Button
          v-if="viewing && !readOnly && showEventTab"
          intent="primary"
          :label="$t('APPOINTMENTS_SETUP.MOVE_EDIT')"
          data-testid="edit-appointment"
          type="button"
          @click="startEditing"
        />
        <Button
          v-else-if="!viewing && !readOnly && showEventTab"
          intent="primary"
          :label="
            isCreate
              ? $t('APPOINTMENTS_SETUP.CREATE_APPOINTMENT')
              : $t('SIDEBAR.CALENDAR_PAGE.MODAL.SAVE')
          "
          :is-loading="saving"
          :disabled="confirmDisabled"
          type="button"
          @click="save"
        />
      </div>
    </template>
  </Dialog>
  <CreateNewContactDialog
    v-if="showNewContactDialog"
    ref="newContactDialog"
    @create="createContact"
  />
  <Dialog
    v-if="confirmingDelete"
    ref="cancelDialogRef"
    compact
    type="alert"
    width="sm"
    :title="$t('SIDEBAR.CALENDAR_PAGE.MODAL.CANCEL_CONFIRM_TITLE')"
    :description="
      $t('SIDEBAR.CALENDAR_PAGE.MODAL.CANCEL_CONFIRM_DESCRIPTION', {
        title: originalEvent.summary,
      })
    "
    :is-loading="deleting"
    @confirm="remove"
    @close="confirmingDelete = false"
  >
    <p class="m-0 text-xs text-n-slate-11">
      {{ $t('CALENDAR_INVITATION.MODAL.CANCEL_GOOGLE_EMAIL') }}
    </p>
    <div class="flex flex-col gap-2">
      <p
        v-if="noticeContactId && noticeContactPhone"
        class="m-0 text-xs text-n-slate-11"
      >
        {{ originalEvent.contact.name }} · {{ noticeContactPhone }}
      </p>
      <div class="flex flex-wrap items-center gap-2">
        <label class="inline-flex items-center gap-2 text-sm text-n-slate-12">
          <Checkbox
            :model-value="whatsappWillSend"
            :disabled="deleting || readOnly || Boolean(noticeBlocker)"
            :aria-disabled="Boolean(noticeBlocker)"
            :class="{ 'opacity-50': Boolean(noticeBlocker) }"
            :aria-label="$t('CALENDAR_INVITATION.MODAL.WHATSAPP_NOTIFY')"
            data-testid="cancel-send-whatsapp"
            @update:model-value="onWhatsappToggle"
          />
          {{ $t('CALENDAR_INVITATION.MODAL.WHATSAPP_NOTIFY') }}
        </label>
        <Button
          intent="link"
          size="sm"
          :label="$t('APPOINTMENTS_SETUP.VIEW_MESSAGE')"
          :disabled="deleting || Boolean(noticeBlocker)"
          data-testid="cancel-message-preview"
          type="button"
          @click="openMessagePreview"
        />
      </div>
      <p v-if="noticeBlocker" class="m-0 text-xs text-n-slate-11" role="status">
        {{ noticeBlocker }}
      </p>
    </div>
    <template #footer>
      <div class="flex flex-wrap justify-end gap-2">
        <Button
          intent="secondary"
          :label="$t('DIALOG.BUTTONS.CANCEL')"
          :disabled="deleting"
          type="button"
          @click="cancelDialogRef.close()"
        />
        <Button
          intent="destructive"
          :label="$t('SIDEBAR.CALENDAR_PAGE.MODAL.DELETE_CONFIRM')"
          :is-loading="deleting"
          type="button"
          data-testid="confirm-cancel-appointment"
          @click="remove"
        />
      </div>
    </template>
  </Dialog>
  <EventNoticePreview
    v-if="showInvitationPreview"
    ref="messagePreviewRef"
    :confirming-delete="confirmingDelete"
    :google-will-send="googleWillSend"
    :invitation-expanded="invitationExpanded"
    :read-only="readOnly"
    :viewing="viewing"
    :invitation-own="invitationOwn"
    :invitation-preview="invitationPreview"
    :google-preview-off-reason="googlePreviewOffReason"
    :whatsapp-will-send="whatsappWillSend"
    :whatsapp-preview="whatsappPreview"
    :preview-mode="previewMode"
    :template-language="confirmationTemplate?.language || ''"
    :whatsapp-off-reason="whatsappOffReason"
    :send-whatsapp-template="sendWhatsappTemplate"
    :notice-mode="noticeMode"
    @close="showInvitationPreview = false"
    @edit-google="openInvitationEditor"
  />
  <Dialog
    v-if="invitationExpanded"
    ref="invitationEditorRef"
    compact
    width="5xl"
    body-scroll
    :title="$t('CALENDAR_INVITATION.MODAL.EDIT_GOOGLE_MESSAGE')"
    :description="$t('CALENDAR_INVITATION.MODAL.HELP')"
    :show-confirm-button="false"
    :cancel-button-label="$t('CITAS_SCREEN.CLOSE')"
    @close="invitationExpanded = false"
  >
    <InvitationEditor
      :model-value="invitationShown"
      :preview="invitationPreview"
      :preview-title="summary"
      :preview-recipient="attendeeEmail"
      :disabled="readOnly"
      data-testid="invitation-section"
      @update:model-value="onInvitationInput"
    />
    <div class="flex items-center gap-2">
      <Button
        v-if="invitationOwn"
        type="button"
        intent="link"
        size="sm"
        :label="$t('CALENDAR_INVITATION.MODAL.USE_ACCOUNT')"
        :disabled="readOnly"
        data-testid="invitation-use-account"
        @click="useAccountInvitation"
      />
    </div>
    <template #footer>
      <div class="flex justify-end">
        <Button
          intent="secondary"
          :label="$t('CITAS_SCREEN.CLOSE')"
          type="button"
          @click="invitationEditorRef.close()"
        />
      </div>
    </template>
  </Dialog>
</template>
