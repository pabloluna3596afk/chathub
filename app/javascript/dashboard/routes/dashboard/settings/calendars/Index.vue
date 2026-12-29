<script setup>
import { computed, onMounted, reactive, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import {
  CalendarResourcesAPI,
  CalendarServicesAPI,
  CalendarSchedulesAPI,
} from 'dashboard/api/integrations/calendarBooking';
import Button from 'dashboard/components-next/button/Button.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import SettingsFieldSection from 'dashboard/components-next/Settings/SettingsFieldSection.vue';
import SettingsAccordion from 'dashboard/components-next/Settings/SettingsAccordion.vue';
import AgentSelector from 'dashboard/components-next/Settings/AgentSelector.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import CalendarPeople from '../citas/CalendarPeople.vue';
import CalendarServices from '../citas/CalendarServices.vue';
import CalendarScheduleEditor from '../citas/CalendarScheduleEditor.vue';
import CalendarConnectionSettings from '../citas/CalendarConnectionSettings.vue';
import CalendarOnboarding from '../citas/CalendarOnboarding.vue';
import CitasStepMessages from '../citas/CitasStepMessages.vue';
import CitasStepInvitation from '../citas/CitasStepInvitation.vue';
import CitasContactData from '../citas/CitasContactData.vue';
import CitasAssistantSettings from '../citas/CitasAssistantSettings.vue';
import { useCitasPanel } from '../citas/useCitasPanel';
import { formatCalendarSchedule } from 'dashboard/helper/calendarScheduleLabel';
import CalendarBooking from 'dashboard/api/integrations/calendarBooking';

const GOOGLE_PROVIDER_NAME = 'Google';
const { t, locale } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const { accountId, isCloudFeatureEnabled, accountScopedRoute } = useAccount();
const panel = useCitasPanel({
  store,
  accountId,
  captainEnabled: () => isCloudFeatureEnabled(FEATURE_FLAGS.CAPTAIN),
});
const {
  connections,
  calendars: googleCalendars,
  calendarErrors,
  googleConfigured,
  loading,
  errors,
  assistants,
  attributes,
  templateState,
  templateData,
} = panel;
const calendars = ref([]);
const resources = ref([]);
const services = ref([]);
const general = ref(null);
const setup = ref({});
const ready = ref(false);
const failed = ref(false);
const search = ref('');
const legacyTabs = {
  servicios: 'services',
  mensajes: 'messages',
  invitacion: 'messages',
};
const tab = ref(
  route.query.message ? 'messages' : legacyTabs[route.query.tab] || 'calendars'
);
const detailTab = ref(route.query.tab === 'horario' ? 'general' : 'settings');
const onboardingDismissed = ref(false);
const peopleEditor = ref(null);
const scheduleEditor = ref(null);
const aiEditor = ref(null);
const dirty = reactive({ hours: false, ai: false });
const saving = ref(false);
const saveError = ref('');
const forms = reactive({});
const saved = ref('{}');
const selectedId = computed(() =>
  route.params.calendarId ? Number(route.params.calendarId) : null
);
const selected = computed(() =>
  calendars.value.find(item => item.id === selectedId.value)
);
const selectedForm = computed(() => forms[selectedId.value]);
const agents = computed(() => store.getters['agents/getAgents'] || []);
const ownPeople = computed(() =>
  resources.value.filter(
    item => item.calendar_connection_calendar_id === selectedId.value
  )
);
const connectionState = computed(() => ({
  connections: connections.value,
  calendars: googleCalendars.value,
  errors: calendarErrors,
  configured: googleConfigured.value,
  loading: loading.connections,
}));
const connected = computed(() => connections.value.length > 0);
const onboarding = computed(
  () =>
    ready.value &&
    !loading.connections &&
    !setup.value.completed &&
    !onboardingDismissed.value &&
    (!connected.value || setup.value.business_type)
);
const snapshot = () => JSON.stringify(forms);
const permissionsDirty = computed(() => snapshot() !== saved.value);
const hasChanges = computed(
  () => permissionsDirty.value || dirty.hours || dirty.ai
);
const resetForms = () => {
  calendars.value.forEach(calendar => {
    forms[calendar.id] = {
      all_team_access: calendar.all_team_access ?? true,
      member_ids: [...(calendar.member_ids || [])],
      ai_enabled: calendar.ai_enabled ?? true,
    };
  });
  saved.value = snapshot();
};
const loadCatalog = async () => {
  failed.value = false;
  try {
    const [people, offerings, schedules, progress] = await Promise.all([
      CalendarResourcesAPI.get(),
      CalendarServicesAPI.get(),
      CalendarSchedulesAPI.get(),
      CalendarBooking.setup(),
    ]);
    resources.value = people.data.payload;
    services.value = offerings.data.payload;
    calendars.value = schedules.data.payload;
    general.value = schedules.data.general;
    setup.value = progress.data;
    if (!permissionsDirty.value || !ready.value) resetForms();
    ready.value = true;
  } catch {
    failed.value = true;
  }
};
const refresh = async () => {
  await Promise.all([panel.loadConnections(), loadCatalog()]);
};
const reviewHours = async () => {
  onboardingDismissed.value = true;
  const { data } = await CalendarBooking.completeSetup();
  setup.value = data;
  detailTab.value = 'hours';
  if (calendars.value.length)
    router.push({
      name: 'settings_calendar',
      params: { calendarId: calendars.value[0].id },
    });
};
const rows = computed(() =>
  calendars.value
    .map(calendar => ({
      ...calendar,
      people:
        resources.value
          .filter(
            item =>
              item.active &&
              item.calendar_connection_calendar_id === calendar.id
          )
          .map(item => item.name)
          .join(', ') || '—',
      google:
        connections.value.find(
          item => item.id === calendar.calendar_connection_id
        )?.email || '—',
      hours:
        formatCalendarSchedule(calendar, locale.value, t) ||
        t('APPOINTMENTS_SETUP.CLOSED_DAY'),
    }))
    .filter(
      item =>
        !search.value ||
        [item.summary, item.people, item.google].some(value =>
          value.toLocaleLowerCase().includes(search.value.toLocaleLowerCase())
        )
    )
);
const columns = computed(() => [
  {
    key: 'summary',
    label: t('CALENDAR_SETTINGS.CALENDAR'),
    class: 'w-1/3',
  },
  { key: 'people', label: t('CALENDAR_SETTINGS.PEOPLE') },
  { key: 'google', label: 'Google' },
  { key: 'hours', label: t('CALENDAR_SETTINGS.HOURS') },
]);
const tabs = computed(() =>
  (selectedId.value
    ? ['settings', 'collaborators', 'hours', 'ai']
    : ['calendars', 'services', 'messages']
  ).map(value => ({
    value,
    label: t(`CALENDAR_SETTINGS.${value.toUpperCase()}`),
  }))
);
const activeTab = computed(() =>
  selectedId.value ? detailTab.value : tab.value
);
const selectTab = value => {
  if (selectedId.value) detailTab.value = value;
  else tab.value = value;
};
const openCalendar = row => {
  detailTab.value = 'settings';
  router.push({ name: 'settings_calendar', params: { calendarId: row.id } });
};
const discard = () => {
  resetForms();
  scheduleEditor.value?.discard();
  aiEditor.value?.discard();
  saveError.value = '';
};
const save = async () => {
  saving.value = true;
  saveError.value = '';
  try {
    const original = JSON.parse(saved.value);
    await calendars.value.reduce(async (previous, calendar) => {
      await previous;
      if (
        JSON.stringify(forms[calendar.id]) !==
        JSON.stringify(original[calendar.id])
      ) {
        const { data } = await CalendarSchedulesAPI.update(
          calendar.id,
          forms[calendar.id]
        );
        Object.assign(calendar, data.payload);
        original[calendar.id] = { ...forms[calendar.id] };
        saved.value = JSON.stringify(original);
      }
    }, Promise.resolve());
    if (dirty.hours && !(await scheduleEditor.value.save()))
      throw new Error('schedule');
    if (dirty.ai) await aiEditor.value.save();
    if (hasChanges.value) saveError.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } catch {
    saveError.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } finally {
    saving.value = false;
  }
};
onMounted(async () => {
  await Promise.all([
    refresh(),
    store.dispatch('agents/get'),
    panel.loadAttributes(),
    panel.loadTemplateState(),
    ...(isCloudFeatureEnabled(FEATURE_FLAGS.CAPTAIN)
      ? [panel.loadAssistants()]
      : []),
  ]);
});
</script>

<template>
  <SettingsLayout
    class="min-w-0 [&>main]:flex [&>main]:flex-1 [&>main]:min-h-[calc(100dvh-8rem)]"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="search"
        :title="selected?.summary || $t('CALENDAR_SETTINGS.TITLE')"
        :description="$t('CALENDAR_SETTINGS.DESCRIPTION')"
        :search-placeholder="!selectedId ? $t('CALENDAR_SETTINGS.SEARCH') : ''"
      >
        <template #actions>
          <Button
            v-if="!selectedId"
            intent="primary"
            :label="$t('CALENDAR_SETTINGS.ADD')"
            :disabled="!connected"
            @click="peopleEditor.open(null)"
          />
          <RouterLink
            v-else
            :to="accountScopedRoute('settings_calendars')"
            class="ui-link"
          >
            {{ $t('CALENDAR_SETTINGS.BACK') }}
          </RouterLink>
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <div
        class="flex min-w-0 w-full max-w-[72rem] flex-1 flex-col gap-3 pb-20 md:pb-4 [&>.sticky]:mt-auto"
      >
        <p
          v-if="failed || errors.connections"
          role="alert"
          class="m-0 flex items-center gap-2 text-body-main text-n-ruby-11"
        >
          {{ $t('APPOINTMENTS_SETUP.ERROR')
          }}<Button
            intent="secondary"
            :label="$t('APPOINTMENTS_SETUP.RETRY')"
            @click="refresh"
          />
        </p>
        <CalendarOnboarding
          v-if="onboarding && !selectedId"
          :setup="setup"
          :state="connectionState"
          :connected="connected"
          @updated="refresh"
          @hours="reviewHours"
          @dismiss="onboardingDismissed = true"
        />
        <TabBar
          :tabs="tabs"
          :initial-active-tab="
            Math.max(
              0,
              tabs.findIndex(item => item.value === activeTab)
            )
          "
          :tab-list-label="$t('CALENDAR_SETTINGS.TITLE')"
          @tab-changed="selectTab($event.value)"
        />
        <p
          v-if="!ready"
          role="status"
          class="m-0 text-body-main text-n-slate-11"
        >
          {{ $t('APPOINTMENTS_SETUP.LOADING') }}
        </p>
        <p
          v-else-if="selectedId && !selected"
          role="alert"
          class="m-0 text-body-main text-n-ruby-11"
        >
          {{ $t('APPOINTMENTS_SETUP.NO_CALENDAR') }}
        </p>
        <div
          v-show="!selectedId && tab === 'calendars'"
          class="flex min-w-0 flex-col gap-3"
        >
          <CompactTable
            :columns="columns"
            :rows="rows"
            :label="$t('CALENDAR_SETTINGS.TITLE')"
            :row-label="row => row.summary"
            clickable
            :is-loading="!ready"
            :empty-message="$t('APPOINTMENTS_SETUP.NO_CALENDAR')"
            @row-click="openCalendar"
          >
            <template #empty>
              <ListNoResults
                v-if="search.trim()"
                :query="search"
                @clear="search = ''"
              />
              <span v-else>{{ $t('APPOINTMENTS_SETUP.NO_CALENDAR') }}</span>
            </template>
          </CompactTable>
          <SettingsAccordion :title="GOOGLE_PROVIDER_NAME">
            <CalendarConnectionSettings
              :state="connectionState"
              @updated="refresh"
              @retry="refresh"
            />
          </SettingsAccordion>
          <Button
            intent="link"
            class="self-start"
            :label="$t('APPOINTMENTS_SETUP.GENERAL_HOURS')"
            @click="detailTab = 'general'"
          />
        </div>
        <CalendarServices
          v-show="!selectedId && tab === 'services'"
          :services="services"
          :resources="resources"
          @updated="loadCatalog"
        />
        <div
          v-show="!selectedId && tab === 'messages'"
          class="flex min-w-0 flex-col gap-3"
        >
          <CitasStepMessages
            :step="0"
            :connected="connected"
            expanded
            :disabled="!connected"
            :template-data="templateData"
            :template-state="templateState"
            :loading="loading.templates"
            :error="errors.templates"
            :refresh="panel.loadTemplateState"
          >
            <CitasStepInvitation :disabled="!connected" />
          </CitasStepMessages>
          <CitasContactData
            :attributes="attributes"
            :loading="loading.attributes"
            :error="errors.attributes"
            expanded
            @retry="panel.loadAttributes"
          />
        </div>
        <div v-show="selectedId && detailTab === 'settings'">
          <CalendarPeople
            ref="peopleEditor"
            hide-add
            :resources="selectedId ? ownPeople : []"
            :calendars="calendars"
            :connections="connections"
            @updated="loadCatalog"
          />
        </div>
        <div
          v-if="selectedForm"
          v-show="detailTab === 'collaborators'"
          class="flex flex-col gap-3"
        >
          <SettingsFieldSection
            :label="$t('CALENDAR_SETTINGS.COLLABORATORS')"
            :help-text="$t('CALENDAR_SETTINGS.ACCESS_HELP')"
          >
            <label
              class="m-0 flex items-center gap-2 text-body-main text-n-slate-12"
              ><Checkbox v-model="selectedForm.all_team_access" />{{
                $t('CALENDAR_SETTINGS.ALL_TEAM')
              }}</label
            >
          </SettingsFieldSection>
          <SettingsFieldSection
            v-if="!selectedForm.all_team_access"
            :label="$t('CALENDAR_SETTINGS.AGENTS')"
          >
            <AgentSelector v-model="selectedForm.member_ids" :agents="agents" />
          </SettingsFieldSection>
        </div>
        <CalendarScheduleEditor
          v-if="ready"
          v-show="
            (selectedId && detailTab === 'hours') ||
            (!selectedId && detailTab === 'general')
          "
          ref="scheduleEditor"
          external-save
          :selected-calendar-id="selectedId || 'general'"
          :general="general"
          :resources="resources"
          :calendars="calendars"
          @dirty="dirty.hours = $event"
          @updated="loadCatalog"
          @general="
            router.push(accountScopedRoute('settings_calendars'));
            detailTab = 'general';
          "
        />
        <div
          v-if="selectedForm"
          v-show="detailTab === 'ai'"
          class="flex flex-col gap-3"
        >
          <SettingsFieldSection
            :label="$t('CALENDAR_SETTINGS.AI')"
            :help-text="$t('CALENDAR_SETTINGS.AI_HELP')"
          >
            <label
              class="m-0 flex items-center gap-2 text-body-main text-n-slate-12"
              ><Checkbox v-model="selectedForm.ai_enabled" />{{
                $t('CALENDAR_SETTINGS.AI_ENABLED')
              }}</label
            >
          </SettingsFieldSection>
          <CitasAssistantSettings
            v-if="isCloudFeatureEnabled(FEATURE_FLAGS.CAPTAIN)"
            ref="aiEditor"
            :assistants="assistants"
            :loading="loading.assistants"
            @dirty="dirty.ai = $event"
            @updated="panel.loadAssistants"
          />
        </div>
        <SaveBar
          :has-changes="hasChanges"
          :saving="saving"
          :error="saveError"
          @save="save"
          @discard="discard"
        />
      </div>
    </template>
  </SettingsLayout>
</template>
