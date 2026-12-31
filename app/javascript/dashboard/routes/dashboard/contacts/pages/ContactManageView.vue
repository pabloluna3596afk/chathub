<script setup>
import { watch, computed, ref, provide } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useRoute, useRouter } from 'vue-router';

import ContactsDetailsLayout from 'dashboard/components-next/Contacts/ContactsDetailsLayout.vue';
import LoadErrorNotice from 'next/LoadErrorNotice.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ContactDetails from 'dashboard/components-next/Contacts/Pages/ContactDetails.vue';
import ContactConversationColumnMenu from 'dashboard/components-next/Contacts/ContactsSidebar/ContactConversationColumnMenu.vue';
import ContactNotes from 'dashboard/components-next/Contacts/ContactsSidebar/ContactNotes.vue';
import ContactHistory from 'dashboard/components-next/Contacts/ContactsSidebar/ContactHistory.vue';
import ContactMedia from 'dashboard/components-next/Contacts/ContactsSidebar/ContactMedia.vue';
import ContactConversationMetrics from 'dashboard/components-next/Contacts/ContactConversationMetrics.vue';
import ConversationTasksPanel from 'dashboard/components-next/InternalTasks/ConversationTasksPanel.vue';
import CalendarEventsList from 'dashboard/components/widgets/conversation/CalendarEventsList.vue';
import ConversationOpportunityPanel from 'dashboard/components-next/SalesPipeline/ConversationOpportunityPanel.vue';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import {
  ROLES,
  CONVERSATION_PERMISSIONS,
} from 'dashboard/constants/permissions';

provide('compactActionMenu', true);

const store = useStore();
const route = useRoute();
const router = useRouter();

const contact = useMapGetter('contacts/getContactById');
const uiFlags = useMapGetter('contacts/getUIFlags');
const { isFeatureFlagEnabled, checkPermissions } = usePolicy();
const showSales = computed(
  () =>
    isFeatureFlagEnabled(FEATURE_FLAGS.SALES_PIPELINE) &&
    checkPermissions(ROLES)
);
const showTasks = computed(
  () =>
    isFeatureFlagEnabled(FEATURE_FLAGS.INTERNAL_TASKS) &&
    checkPermissions(ROLES)
);
const showAppointments = computed(
  () =>
    isFeatureFlagEnabled(FEATURE_FLAGS.CALENDAR) &&
    checkPermissions([...ROLES, ...CONVERSATION_PERMISSIONS])
);
const conversations = useMapGetter(
  'contactConversations/getAllConversationsByContactId'
);
const conversationId = computed(
  () => conversations.value(route.params.contactId)?.[0]?.id || null
);

const hasConversations = computed(
  () => (conversations.value(route.params.contactId) || []).length > 0
);

const contactDetailsRef = ref(null);
const appointmentEvents = ref(null);

const isFetchingItem = computed(() => uiFlags.value.isFetchingItem);
const isMergingContact = computed(() => uiFlags.value.isMerging);
const isUpdatingContact = computed(() => uiFlags.value.isUpdating);

const selectedContact = computed(() => contact.value(route.params.contactId));

const showSpinner = computed(
  () => isFetchingItem.value || isMergingContact.value
);

const { t } = useI18n();

const goToContactsList = () => {
  const previous = window.history.state?.back;
  const previousRoute = previous ? router.resolve(previous) : null;
  const listRoutes = [
    'contacts_dashboard_index',
    'contacts_dashboard_segments_index',
    'contacts_dashboard_labels_index',
    'contacts_dashboard_active',
  ];
  if (
    previousRoute?.params.accountId === route.params.accountId &&
    listRoutes.includes(previousRoute?.name)
  ) {
    router.back();
  } else {
    router.push({
      name: 'contacts_dashboard_index',
      params: { accountId: route.params.accountId },
      query: { ...route.query, page: route.query.page || 1 },
    });
  }
};

const fetchActiveContact = async () => {
  const { contactId } = route.params;
  if (contactId) {
    await store.dispatch('contacts/show', { id: contactId });
    if (route.params.contactId !== contactId || uiFlags.value.hasFetchItemError)
      return;
    await store.dispatch('contacts/fetchContactableInbox', contactId);
  }
};

const openEditContact = () => {
  contactDetailsRef.value?.openEdit?.();
};

const fetchAttributes = () => {
  store.dispatch('attributes/get');
};

const toggleContactBlock = async isBlocked => {
  const ALERT_MESSAGES = {
    success: {
      block: t('CONTACTS_LAYOUT.HEADER.ACTIONS.BLOCK_SUCCESS_MESSAGE'),
      unblock: t('CONTACTS_LAYOUT.HEADER.ACTIONS.UNBLOCK_SUCCESS_MESSAGE'),
    },
    error: {
      block: t('CONTACTS_LAYOUT.HEADER.ACTIONS.BLOCK_ERROR_MESSAGE'),
      unblock: t('CONTACTS_LAYOUT.HEADER.ACTIONS.UNBLOCK_ERROR_MESSAGE'),
    },
  };

  try {
    await store.dispatch(`contacts/update`, {
      ...selectedContact.value,
      blocked: !isBlocked,
    });
    useAlert(
      isBlocked ? ALERT_MESSAGES.success.unblock : ALERT_MESSAGES.success.block
    );
  } catch (error) {
    useAlert(
      isBlocked ? ALERT_MESSAGES.error.unblock : ALERT_MESSAGES.error.block
    );
  }
};

watch(
  () => route.params.contactId,
  () => {
    appointmentEvents.value = null;
    fetchActiveContact();
    fetchAttributes();
  },
  { immediate: true }
);
</script>

<template>
  <div
    class="flex flex-col justify-between flex-1 w-full min-w-0 h-full m-0 overflow-hidden bg-n-surface-1"
  >
    <ContactsDetailsLayout
      :selected-contact="selectedContact"
      :is-updating="isUpdatingContact"
      @go-to-contacts-list="goToContactsList"
      @toggle-block="toggleContactBlock"
      @edit="openEditContact"
    >
      <div
        v-if="showSpinner"
        class="flex items-center justify-center py-10 text-n-slate-11"
      >
        <Spinner />
      </div>
      <LoadErrorNotice
        v-else-if="uiFlags.hasFetchItemError"
        :title="t('CONTACTS_LAYOUT.DETAILS.LOAD_ERROR')"
        @retry="fetchActiveContact"
      />
      <div
        v-else-if="selectedContact"
        :key="selectedContact.id"
        class="grid min-w-0 grid-cols-1 items-start gap-5 pb-6 lg:grid-cols-[18.75rem_minmax(0,1fr)]"
      >
        <ContactDetails
          ref="contactDetailsRef"
          :selected-contact="selectedContact"
          :appointment-events="appointmentEvents"
        />
        <div class="flex min-w-0 flex-col gap-5">
          <section
            v-if="showSales"
            class="min-w-0 rounded-xl border border-n-weak bg-n-alpha-1 p-4 dark:bg-n-solid-2"
          >
            <ConversationOpportunityPanel
              :account-id="route.params.accountId"
              :contact-id="selectedContact.id"
              :conversation-display-id="conversationId"
              contact-view
            />
          </section>
          <div
            v-if="showTasks || showAppointments"
            class="grid min-w-0 grid-cols-1 gap-4"
            :class="{ 'xl:grid-cols-2': showTasks && showAppointments }"
          >
            <section
              v-if="showTasks"
              class="h-full min-w-0 rounded-xl border border-n-weak bg-n-alpha-1 p-4 dark:bg-n-solid-2"
            >
              <ConversationTasksPanel
                :contact-id="selectedContact.id"
                :conversation-id="conversationId"
              />
            </section>
            <section
              v-if="showAppointments"
              class="h-full min-w-0 rounded-xl border border-n-weak bg-n-alpha-1 p-4 dark:bg-n-solid-2"
            >
              <CalendarEventsList
                :contact-id="selectedContact.id"
                :conversation-id="conversationId"
                :contact-name="selectedContact.name"
                :contact-email="selectedContact.email || ''"
                :contact-phone-number="selectedContact.phoneNumber"
                contact-view
                @events-change="appointmentEvents = $event"
              />
            </section>
          </div>
          <section class="flex min-w-0 flex-col gap-3">
            <div class="flex flex-wrap items-center justify-between gap-2">
              <h4 class="text-sm font-medium text-n-slate-12">
                {{ t('CONTACTS_LAYOUT.SIDEBAR.TABS.HISTORY') }}
              </h4>
              <div class="flex min-w-0 max-w-full items-center gap-2">
                <div
                  class="min-w-0 overflow-x-auto [scrollbar-width:none] [&>div]:w-max [&>div]:flex-nowrap"
                >
                  <ContactConversationMetrics
                    :selected-contact="selectedContact"
                    compact
                  />
                </div>
                <ContactConversationColumnMenu
                  v-if="hasConversations"
                  class="shrink-0"
                />
              </div>
            </div>
            <ContactHistory />
          </section>
          <section class="flex min-w-0 flex-col gap-3">
            <ContactNotes compact />
          </section>
          <section class="flex min-w-0 flex-col gap-3">
            <h4 class="text-sm font-medium text-n-slate-12">
              {{ t('CONTACTS_LAYOUT.SIDEBAR.TABS.MEDIA') }}
            </h4>
            <ContactMedia />
          </section>
        </div>
      </div>
    </ContactsDetailsLayout>
  </div>
</template>
