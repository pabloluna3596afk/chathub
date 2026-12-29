<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useStore } from 'dashboard/composables/store';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import CalendarBooking, {
  CalendarResourcesAPI,
  CalendarServicesAPI,
  CalendarSchedulesAPI,
} from 'dashboard/api/integrations/calendarBooking';
import Button from 'dashboard/components-next/button/Button.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import CitasSettingsSection from './CitasSettingsSection.vue';
import CalendarConnectionSettings from './CalendarConnectionSettings.vue';
import CalendarPeople from './CalendarPeople.vue';
import CalendarServices from './CalendarServices.vue';
import CalendarScheduleEditor from './CalendarScheduleEditor.vue';
import CalendarOnboarding from './CalendarOnboarding.vue';
import CitasAssistantSettings from './CitasAssistantSettings.vue';
import CitasStepMessages from './CitasStepMessages.vue';
import CitasStepInvitation from './CitasStepInvitation.vue';
import CitasContactData from './CitasContactData.vue';
import { useCitasPanel } from './useCitasPanel';

const { accountId, isCloudFeatureEnabled, accountScopedRoute } = useAccount();
const { isAdmin } = useAdmin();
const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const {
  connections,
  calendars: connectionCalendars,
  calendarErrors,
  googleConfigured,
  assistants,
  attributes,
  templateState,
  templateData,
  loading,
  errors,
  loadConnections,
  loadAssistants,
  loadAttributes,
  loadTemplateState,
} = useCitasPanel({
  store,
  accountId,
  captainEnabled: () => isCloudFeatureEnabled(FEATURE_FLAGS.CAPTAIN),
});
const resources = ref([]);
const services = ref([]);
const schedules = ref([]);
const generalSchedule = ref(null);
const setup = ref({});
const catalogError = ref(false);
const catalogReady = ref(false);
const expanded = ref('');
const opened = reactive(new Set());
const visited = reactive(new Set());
const isExpanded = section => opened.has(section) || expanded.value === section;
watch(expanded, value => {
  if (value) visited.add(value);
});
const reminderEnabled = ref(null);
const onboardingDismissed = ref(false);
const dirty = reactive({ invitation: false, hours: false, ai: false });
const saving = ref(false);
const guard = ref(null);
const invitation = ref(null);
const hours = ref(null);
const setHours = element => {
  hours.value = element;
};
const reviewHours = async () => {
  onboardingDismissed.value = true;
  expanded.value = 'hours';
  try {
    const { data } = await CalendarBooking.completeSetup();
    setup.value = data;
  } catch {
    catalogError.value = true;
  }
};
const ai = ref(null);
const connectionHealthy = computed(
  () => !Object.values(calendarErrors).some(Boolean)
);
const connectionState = computed(() => ({
  connections: connections.value,
  calendars: connectionCalendars.value,
  errors: calendarErrors,
  configured: googleConfigured.value,
  loading: loading.connections,
}));
const connected = computed(() => connections.value.length > 0);
const reconnectRequired = computed(() =>
  Object.values(calendarErrors).includes('authorization')
);
const hasChanges = computed(() => Object.values(dirty).some(Boolean));
const onboarding = computed(
  () =>
    catalogReady.value &&
    !loading.connections &&
    !errors.connections &&
    !onboardingDismissed.value &&
    !setup.value.completed &&
    (!connected.value || setup.value.business_type)
);
const loadCatalog = async () => {
  catalogError.value = false;
  try {
    const [people, offerings, calendars, progress] = await Promise.all([
      CalendarResourcesAPI.get(),
      CalendarServicesAPI.get(),
      CalendarSchedulesAPI.get(),
      CalendarBooking.setup(),
    ]);
    resources.value = people.data.payload;
    services.value = offerings.data.payload;
    schedules.value = calendars.data.payload;
    generalSchedule.value = calendars.data.general || null;
    setup.value = progress.data;
    catalogReady.value = true;
  } catch {
    catalogError.value = true;
  }
};
const refreshConnections = async () => {
  await loadConnections();
  await loadCatalog();
};
const refreshServices = async () => {
  try {
    const { data } = await CalendarServicesAPI.get();
    services.value = data.payload;
  } catch {
    catalogError.value = true;
  }
};
const refreshPeople = async () => {
  try {
    const [people, calendars] = await Promise.all([
      CalendarResourcesAPI.get(),
      CalendarSchedulesAPI.get(),
    ]);
    resources.value = people.data.payload;
    schedules.value = calendars.data.payload;
    generalSchedule.value = calendars.data.general || null;
  } catch {
    catalogError.value = true;
  }
};
const discard = () => {
  if (dirty.invitation) invitation.value?.discard();
  if (dirty.hours) hours.value?.discard();
  if (dirty.ai) ai.value?.discard();
};
const toggle = section => {
  const keys =
    section === 'messages' ? ['messages', 'invitation', 'contact'] : [section];
  if (keys.some(isExpanded)) {
    keys.forEach(key => opened.delete(key));
    if (keys.includes(expanded.value)) expanded.value = '';
  } else {
    opened.add(section);
    visited.add(section);
  }
};
const save = async () => {
  saving.value = true;
  try {
    if (dirty.invitation) await invitation.value.save();
    if (dirty.hours) {
      const success = await hours.value.save();
      if (success && setup.value.business_type && !setup.value.completed) {
        const { data } = await CalendarBooking.completeSetup();
        setup.value = data;
      }
    }
    if (dirty.ai) await ai.value.save();
  } finally {
    saving.value = false;
  }
};
const usableSchedules = computed(() =>
  schedules.value.filter(calendar => {
    if (!calendar.is_enabled) return false;
    const weekly = calendar.weekly_intervals;
    return Object.keys(weekly).length
      ? Object.values(weekly).some(spans => spans.length)
      : calendar.working_days.length && calendar.hour_end > calendar.hour_start;
  })
);
const readiness = computed(() => {
  if (reconnectRequired.value) return 'RECONNECT_HELP';
  if (catalogError.value || errors.connections || !connectionHealthy.value)
    return 'ERROR';
  if (!catalogReady.value || loading.connections) return 'LOADING';
  if (!connected.value)
    return resources.value.length ? 'DISCONNECT_HELP' : 'GOOGLE_HELP';
  if (!usableSchedules.value.length) return 'MISSING_HOURS';
  const calendars = new Set(usableSchedules.value.map(calendar => calendar.id));
  const usable = resources.value.filter(
    person =>
      person.active && calendars.has(person.calendar_connection_calendar_id)
  );
  const unstaffed = services.value
    .filter(service => service.active)
    .some(
      service =>
        !usable.some(person =>
          service.calendar_resource_ids.includes(person.id)
        )
    );
  return unstaffed ? 'MISSING_SERVICE_PEOPLE' : 'READY_HELP';
});
const readinessText = computed(() => {
  if (loading.templates) return t('APPOINTMENTS_SETUP.LOADING');
  if (errors.templates) return t('APPOINTMENTS_SETUP.ERROR');
  if (readiness.value !== 'READY_HELP')
    return t(`APPOINTMENTS_SETUP.${readiness.value}`);
  const approved = templateState.value.functions
    .find(item => item.key === 'reminder')
    ?.perWaba.some(item => item.state === 'approved');
  if (!approved) return t('APPOINTMENTS_SETUP.READY_HELP');
  return t(
    reminderEnabled.value === false
      ? 'APPOINTMENTS_SETUP.READY_REMINDER_OFF'
      : 'APPOINTMENTS_SETUP.READY_COMPLETE'
  );
});
const catalogSummary = text => {
  if (catalogError.value) return t('APPOINTMENTS_SETUP.ERROR');
  if (!catalogReady.value) return t('APPOINTMENTS_SETUP.LOADING');
  return text;
};
const assistantSummary = computed(() => {
  if (loading.assistants) return t('APPOINTMENTS_SETUP.LOADING');
  if (errors.assistants) return t('APPOINTMENTS_SETUP.ERROR');
  const enabled = assistants.value
    .filter(item => item.config?.appointments?.enabled)
    .map(item => item.name)
    .join(', ');
  if (enabled) return enabled;
  return t(
    assistants.value.length
      ? 'APPOINTMENTS_SETUP.AI_DISABLED'
      : 'APPOINTMENTS_SETUP.NO_ASSISTANT'
  );
});
const connectionSummary = computed(() => {
  if (loading.connections) return t('APPOINTMENTS_SETUP.LOADING');
  if (errors.connections) return t('APPOINTMENTS_SETUP.ERROR');
  return connected.value
    ? connections.value.map(item => item.email).join(', ')
    : t('APPOINTMENTS_SETUP.DISCONNECTED');
});
const connectionStatus = computed(() => {
  if (!connectionHealthy.value) return t('APPOINTMENTS_SETUP.ATTENTION');
  return connected.value ? t('APPOINTMENTS_SETUP.CONNECTED') : '';
});
const sections = computed(() => [
  {
    key: 'connection',
    title: t('APPOINTMENTS_SETUP.CONNECTION'),
    summary: connectionSummary.value,
    status: connectionStatus.value,
  },
  {
    key: 'people',
    title: t('APPOINTMENTS_SETUP.PEOPLE'),
    summary: catalogSummary(
      t('APPOINTMENTS_SETUP.PEOPLE_COUNT', {
        count: resources.value.filter(item => item.active).length,
      })
    ),
  },
  {
    key: 'services',
    title: t('APPOINTMENTS_SETUP.SERVICES'),
    summary: catalogSummary(
      t('APPOINTMENTS_SETUP.SERVICES_COUNT', {
        count: services.value.filter(item => item.active).length,
      })
    ),
  },
  {
    key: 'hours',
    title: t('APPOINTMENTS_SETUP.HOURS'),
    summary: catalogSummary(
      t('APPOINTMENTS_SETUP.HOURS_COUNT', {
        count: usableSchedules.value.length,
      })
    ),
  },
]);
watch(
  () => route.query.tab,
  async tab => {
    const aliases = {
      conexion: 'connection',
      calendarios: 'connection',
      personas: 'people',
      servicios: 'services',
      horario: 'hours',
      mensajes: 'messages',
      invitacion: 'invitation',
      agente: 'ai',
    };
    if (aliases[tab]) {
      expanded.value = aliases[tab];
      const query = { ...route.query };
      delete query.tab;
      await router.replace({ query });
    }
  },
  { immediate: true }
);
watch(
  [() => isCloudFeatureEnabled(FEATURE_FLAGS.CAPTAIN), isAdmin],
  ([enabled, admin]) => {
    if (enabled && admin) loadAssistants();
  },
  { immediate: true }
);
onMounted(async () => {
  if (!isAdmin.value) return;
  await Promise.all([
    loadConnections(),
    loadCatalog(),
    loadAttributes(),
    loadTemplateState(),
  ]);
});
</script>

<template>
  <SettingsLayout class="min-w-0">
    <template #header>
      <BaseSettingsHeader
        class="sticky top-0 z-10 max-w-[58rem] bg-n-surface-1 py-2"
        :title="$t('SIDEBAR.CITAS')"
        :description="$t('CITAS_SCREEN.DESCRIPTION')"
      >
        <template v-if="hasChanges" #actions>
          <Button
            type="button"
            intent="secondary"
            :label="$t('APPOINTMENTS_SETUP.DISCARD')"
            :disabled="saving"
            @click="discard"
          />
          <Button
            type="button"
            intent="primary"
            :label="$t('APPOINTMENTS_SETUP.SAVE')"
            :is-loading="saving"
            @click="save"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <p v-if="!isAdmin" class="text-body-main text-n-slate-11">
        {{ $t('CALENDAR_TEMPLATES.ADMIN_ONLY') }}
      </p>
      <div v-else class="flex w-full min-w-0 max-w-[58rem] flex-col gap-3 pb-8">
        <div
          v-if="catalogError || errors.connections"
          role="alert"
          class="flex flex-wrap items-center gap-2 text-body-main text-n-ruby-11"
        >
          {{ $t('APPOINTMENTS_SETUP.ERROR')
          }}<Button
            type="button"
            intent="secondary"
            :label="$t('APPOINTMENTS_SETUP.RETRY')"
            @click="refreshConnections"
          />
        </div>
        <CalendarOnboarding
          v-if="onboarding"
          :setup="setup"
          :connected="connected"
          @updated="refreshConnections"
          @hours="reviewHours"
          @dismiss="onboardingDismissed = true"
        />
        <template v-if="!onboarding">
          <CitasSettingsSection
            v-for="section in sections"
            :key="section.key"
            :title="section.title"
            :description="section.summary"
            :status="section.status || ''"
            :expanded="isExpanded(section.key)"
            :data-testid="`citas-${section.key}-step`"
            @toggle="toggle(section.key)"
          >
            <CalendarConnectionSettings
              v-show="isExpanded('connection')"
              v-if="
                section.key === 'connection' &&
                (visited.has('connection') || isExpanded('connection'))
              "
              :state="connectionState"
              @retry="refreshConnections"
              @updated="refreshConnections"
            />
            <CalendarPeople
              v-show="isExpanded('people')"
              v-if="
                section.key === 'people' &&
                (visited.has('people') || isExpanded('people')) &&
                catalogReady
              "
              :resources="resources"
              :calendars="schedules"
              :connections="connections"
              @updated="refreshPeople"
            />
            <CalendarServices
              v-show="isExpanded('services')"
              v-if="
                section.key === 'services' &&
                (visited.has('services') || isExpanded('services')) &&
                catalogReady
              "
              :services="services"
              :resources="resources"
              @updated="refreshServices"
            />
            <CalendarScheduleEditor
              v-show="isExpanded('hours')"
              v-if="
                section.key === 'hours' &&
                (visited.has('hours') || isExpanded('hours')) &&
                catalogReady
              "
              :ref="setHours"
              :general="generalSchedule"
              :resources="resources"
              :calendars="schedules"
              @dirty="dirty.hours = $event"
              @updated="loadCatalog"
            />
          </CitasSettingsSection>
          <CitasStepMessages
            :connected="connected"
            :expanded="['messages', 'invitation', 'contact'].some(isExpanded)"
            :disabled="!connected"
            :template-data="templateData"
            :template-state="templateState"
            :loading="loading.templates"
            :error="errors.templates"
            :refresh="loadTemplateState"
            @reminder="reminderEnabled = $event"
            @toggle="toggle('messages')"
          >
            <CitasStepInvitation
              ref="invitation"
              :disabled="!connected"
              :expanded="isExpanded('invitation')"
              external-save
              @toggle="toggle('invitation')"
              @dirty="dirty.invitation = $event"
              @discard="discard"
            />
            <CitasContactData
              :attributes="attributes"
              :loading="loading.attributes"
              :error="errors.attributes"
              :expanded="isExpanded('contact')"
              @toggle="toggle('contact')"
              @retry="loadAttributes"
            />
          </CitasStepMessages>
          <CitasSettingsSection
            :title="$t('APPOINTMENTS_SETUP.AI')"
            :description="assistantSummary"
            :expanded="isExpanded('ai')"
            data-testid="citas-ai-step"
            @toggle="toggle('ai')"
          >
            <p
              v-if="isExpanded('ai') && errors.assistants"
              role="alert"
              class="m-0 flex flex-wrap items-center gap-2 text-body-main text-n-ruby-11"
            >
              {{ $t('APPOINTMENTS_SETUP.ERROR') }}
              <Button
                type="button"
                intent="secondary"
                :label="$t('APPOINTMENTS_SETUP.RETRY')"
                @click="loadAssistants"
              />
            </p>
            <CitasAssistantSettings
              v-if="
                (visited.has('ai') || isExpanded('ai')) && !errors.assistants
              "
              v-show="isExpanded('ai')"
              ref="ai"
              :resources="resources"
              :assistants="assistants"
              :loading="loading.assistants"
              @dirty="dirty.ai = $event"
              @updated="loadAssistants"
            />
          </CitasSettingsSection>
          <section
            v-if="catalogReady && !loading.connections"
            class="flex flex-col gap-3 rounded-xl bg-n-alpha-1 p-3.5 text-body-main"
          >
            <h2 class="text-heading-3 text-n-slate-12">
              {{
                $t(
                  readiness === 'READY_HELP'
                    ? 'APPOINTMENTS_SETUP.READY'
                    : 'APPOINTMENTS_SETUP.WHAT_MISSING'
                )
              }}
            </h2>
            <p class="m-0 text-n-slate-11">
              {{ readinessText }}
            </p>
            <RouterLink
              v-if="readiness === 'READY_HELP'"
              :to="accountScopedRoute('calendars_dashboard_index')"
              class="ui-link self-start"
            >
              {{ $t('SIDEBAR.CALENDAR_PAGE.NEW_EVENT') }}
            </RouterLink>
          </section>
        </template>
      </div>
      <UnsavedChangesGuard ref="guard" :has-unsaved-changes="hasChanges" />
    </template>
  </SettingsLayout>
</template>
