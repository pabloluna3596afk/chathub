<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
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
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import CalendarAPI from 'dashboard/api/integrations/calendar';
import CalendarSettingsForm from './CalendarSettingsForm.vue';
import CalendarAssistantStatus from './CalendarAssistantStatus.vue';
import CalendarAITrial from '../citas/CalendarAITrial.vue';
import AgentSelector from 'dashboard/components-next/Settings/AgentSelector.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import SettingsLayout from '../SettingsLayout.vue';
import SettingIntroBanner from 'dashboard/components/widgets/SettingIntroBanner.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import CalendarPeople from '../citas/CalendarPeople.vue';
import CalendarServices from '../citas/CalendarServices.vue';
import CalendarScheduleEditor from '../citas/CalendarScheduleEditor.vue';
import CalendarOnboarding from '../citas/CalendarOnboarding.vue';
import CitasStepMessages from '../citas/CitasStepMessages.vue';
import CitasStepInvitation from '../citas/CitasStepInvitation.vue';
import CitasContactData from '../citas/CitasContactData.vue';
import { useCitasPanel } from '../citas/useCitasPanel';
import { summarizeCalendarSchedule } from 'dashboard/helper/calendarScheduleLabel';
import CalendarBooking from 'dashboard/api/integrations/calendarBooking';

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
const detailTab = ref('settings');
if (['horario', 'general'].includes(route.query.tab))
  detailTab.value = 'general';
if (route.query.tab === 'hours') detailTab.value = 'hours';
const onboardingDismissed = ref(false);
const peopleEditor = ref(null);
const scheduleEditor = ref(null);
const settingsEditor = ref(null);
const connectionBusy = ref(false);
const connectionError = ref('');
const disconnectTarget = ref(null);
const disconnectDialog = ref(null);

const dirty = reactive({ hours: false, settings: false });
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
const selectedConnection = computed(() =>
  connections.value.find(
    item => item.id === selected.value?.calendar_connection_id
  )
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
  () => permissionsDirty.value || dirty.hours || dirty.settings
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
          .join(', ') || t('CALENDAR_SETTINGS.MISSING_PERSON'),
      resource: resources.value.find(
        item =>
          item.active && item.calendar_connection_calendar_id === calendar.id
      ),
      google:
        connections.value.find(
          item => item.id === calendar.calendar_connection_id
        )?.email || '',
      hours: summarizeCalendarSchedule(calendar, locale.value, t),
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
    priority: 'essential',
    minWidth: 14,
  },
  {
    key: 'people',
    label: t('CALENDAR_SETTINGS.PEOPLE'),
    priority: 'useful',
    minWidth: 12,
    class: 'w-48',
    subtitle: true,
    name: true,
  },
  {
    key: 'google',
    label: 'Google',
    priority: 'extra',
    minWidth: 14,
    class: 'w-56',
    subtitle: true,
    name: true,
  },
  {
    key: 'hours',
    label: t('CALENDAR_SETTINGS.HOURS'),
    priority: 'essential',
    minWidth: 12,
    class: 'w-48',
  },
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
const editingGeneral = computed(
  () => !selectedId.value && detailTab.value === 'general'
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
  settingsEditor.value?.discard();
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
    if (dirty.settings) await settingsEditor.value.save();
    if (hasChanges.value) saveError.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } catch {
    saveError.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } finally {
    saving.value = false;
  }
};
const connect = async () => {
  connectionBusy.value = true;
  connectionError.value = '';
  try {
    const { data } = await CalendarAPI.startOAuth();
    window.location.assign(data.url);
  } catch {
    connectionError.value = t('APPOINTMENTS_SETUP.ERROR');
    connectionBusy.value = false;
  }
};
const toggleCalendar = async calendar => {
  connectionBusy.value = true;
  connectionError.value = '';
  try {
    await CalendarAPI.updateCalendars(calendar.calendar_connection_id, [
      {
        external_id: calendar.external_id,
        is_enabled: !calendar.is_enabled,
      },
    ]);
    await refresh();
  } catch {
    connectionError.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } finally {
    connectionBusy.value = false;
  }
};
const requestDisconnect = calendar => {
  disconnectTarget.value = connections.value.find(
    item => item.id === calendar.calendar_connection_id
  );
  disconnectDialog.value.open();
};
const disconnectNames = computed(() =>
  calendars.value
    .filter(item => item.calendar_connection_id === disconnectTarget.value?.id)
    .map(item => item.summary)
    .join(', ')
);
const disconnect = async () => {
  connectionBusy.value = true;
  connectionError.value = '';
  try {
    await CalendarAPI.disconnect(disconnectTarget.value.id);
    disconnectDialog.value.close();
    if (selectedId.value)
      await router.push(accountScopedRoute('settings_calendars'));
    await refresh();
  } catch {
    connectionError.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } finally {
    connectionBusy.value = false;
  }
};
const rowActions = calendar => [
  {
    action: 'edit',
    label: t('CALENDAR_SETTINGS.EDIT'),
    icon: 'i-lucide-pencil',
  },
  ...(calendarErrors[calendar.calendar_connection_id]
    ? [
        {
          action: 'reconnect',
          label: t('APPOINTMENTS_SETUP.RECONNECT'),
          icon: 'i-lucide-refresh-cw',
        },
      ]
    : []),
  {
    action: 'toggle',
    label: t(
      calendar.is_enabled
        ? 'CALENDAR_SETTINGS.STOP_USING'
        : 'CALENDAR_SETTINGS.RESUME'
    ),
    icon: calendar.is_enabled ? 'i-lucide-pause' : 'i-lucide-play',
  },
  {
    action: 'delete',
    label: t('CALENDAR_SETTINGS.DISCONNECT_ACCOUNT'),
    icon: 'i-lucide-unplug',
  },
];
const handleAction = ({ row, action }) => {
  if (connectionBusy.value) return;
  if (action === 'edit') openCalendar(row);
  if (action === 'toggle') toggleCalendar(row);
  if (action === 'reconnect') connect();
  if (action === 'delete') requestDisconnect(row);
};
const messagesVisited = ref(false);
watch(
  () => !selectedId.value && tab.value === 'messages',
  visible => {
    if (!visible || messagesVisited.value) return;
    messagesVisited.value = true;
    panel.loadAttributes();
    panel.loadTemplateState();
  },
  { immediate: true }
);
onMounted(async () => {
  await Promise.all([
    refresh(),
    store.dispatch('agents/get'),
    ...(isCloudFeatureEnabled(FEATURE_FLAGS.CAPTAIN)
      ? [panel.loadAssistants()]
      : []),
  ]);
});
</script>

<template>
  <SettingsLayout
    class="min-w-0 [&>main]:flex [&>main]:flex-1"
    :scroll-body="Boolean(selectedId)"
    :class="
      selectedId
        ? 'gap-0 [&>main]:min-h-0'
        : '[&>main]:min-h-[calc(100dvh-8rem)]'
    "
  >
    <template #header>
      <SettingIntroBanner
        v-if="selectedId"
        :header-title="selected?.summary || $t('CALENDAR_SETTINGS.TITLE')"
        :header-identifier="selectedConnection?.email || ''"
      >
        <woot-tabs
          class="[&_ul]:p-0 top-px relative"
          :index="
            Math.max(
              0,
              tabs.findIndex(item => item.value === activeTab)
            )
          "
          :border="false"
          @change="selectTab(tabs[$event].value)"
        >
          <woot-tabs-item
            v-for="(item, index) in tabs"
            :key="item.value"
            :index="index"
            :name="item.label"
            :show-badge="false"
            is-compact
          />
        </woot-tabs>
      </SettingIntroBanner>
      <BaseSettingsHeader
        v-else
        :title="
          editingGeneral
            ? $t('CALENDAR_SETTINGS.GENERAL_HOURS')
            : $t('CALENDAR_SETTINGS.TITLE')
        "
      >
        <template #actions>
          <Button
            v-if="!editingGeneral"
            intent="primary"
            :label="$t('CALENDAR_SETTINGS.ADD')"
            @click="peopleEditor.open(null)"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <div
        class="flex min-w-0 w-full flex-1 flex-col gap-3 pb-20 md:pb-4 [&>.sticky]:mt-auto"
        :class="selectedId ? 'mx-auto max-w-7xl px-6 pt-8' : 'max-w-[72rem]'"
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
        <p
          v-if="connectionError"
          role="alert"
          class="m-0 text-body-main text-n-ruby-11"
        >
          {{ connectionError }}
        </p>
        <div
          v-for="connection in connections.filter(
            item => calendarErrors[item.id]
          )"
          :key="connection.id"
          role="alert"
          class="flex flex-wrap items-center gap-2 text-body-main text-n-ruby-11"
        >
          <span
            >{{ connection.email }}:
            {{
              $t(
                calendarErrors[connection.id] === 'authorization'
                  ? 'APPOINTMENTS_SETUP.CONNECTION_PERMISSION'
                  : 'APPOINTMENTS_SETUP.CONNECTION_TEMPORARY'
              )
            }}</span
          >
          <Button
            intent="secondary"
            :label="$t('APPOINTMENTS_SETUP.RECONNECT')"
            :disabled="connectionBusy || !googleConfigured"
            @click="connect"
          />
        </div>
        <CalendarOnboarding
          v-if="onboarding && !selectedId"
          :setup="setup"
          :state="connectionState"
          :connected="connected"
          @updated="refresh"
          @hours="reviewHours"
          @dismiss="onboardingDismissed = true"
        />
        <Button
          v-if="editingGeneral"
          intent="link"
          class="self-start"
          :label="$t('CALENDAR_SETTINGS.BACK')"
          @click="
            route.query.calendar
              ? router.push({
                  name: 'settings_calendar',
                  params: { calendarId: route.query.calendar },
                  query: { tab: 'hours' },
                })
              : (detailTab = 'settings')
          "
        />
        <TabBar
          v-if="!selectedId && !editingGeneral"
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
          v-show="!selectedId && !editingGeneral && tab === 'calendars'"
          class="flex min-w-0 flex-col gap-3"
        >
          <ListToolbar
            v-model:search-query="search"
            class="relative z-10 shrink-0"
            :search-placeholder="$t('CALENDAR_SETTINGS.SEARCH')"
            :count="rows.length"
            :total-label="search.trim() ? String(calendars.length) : ''"
            @clear="search = ''"
          />
          <CompactTable
            row-actions-menu
            :row-actions="rowActions"
            :columns="columns"
            :rows="rows"
            :label="$t('CALENDAR_SETTINGS.TITLE')"
            :row-label="row => row.summary"
            clickable
            :is-loading="!ready"
            :empty-message="$t('APPOINTMENTS_SETUP.NO_CALENDAR')"
            @row-click="openCalendar"
            @action="handleAction"
          >
            <template #leading="{ row, size }">
              <span
                v-if="row.resource?.kind === 'place'"
                class="i-lucide-building-2 size-5 shrink-0 text-n-slate-11"
                aria-hidden="true"
              />
              <Avatar
                v-else
                :name="row.resource?.name || row.summary"
                :src="row.resource?.thumbnail || ''"
                :size="size"
                rounded-full
                :class="{ 'opacity-50': !row.is_enabled }"
              />
            </template>
            <template #title="{ row }">
              <span
                class="inline-grid min-w-0 max-w-full items-baseline gap-2"
                :class="
                  row.is_enabled
                    ? 'grid-cols-1'
                    : 'grid-cols-[minmax(0,1fr)_auto]'
                "
              >
                <span
                  class="truncate"
                  :class="{ 'text-n-slate-11': !row.is_enabled }"
                  >{{ row.summary }}</span
                >
                <span
                  v-if="!row.is_enabled"
                  class="whitespace-nowrap font-normal text-n-slate-11"
                  >{{ $t('CALENDAR_SETTINGS.UNUSED') }}</span
                >
              </span>
            </template>
            <template #cell-people="{ row }">
              <span :class="{ 'text-n-slate-11': !row.is_enabled }">{{
                row.people
              }}</span>
            </template>
            <template #cell-google="{ row }">
              <span :class="{ 'text-n-slate-11': !row.is_enabled }">{{
                row.google
              }}</span>
            </template>
            <template #cell-hours="{ row }">
              <span
                class="whitespace-normal"
                :class="{ 'text-n-slate-11': !row.is_enabled }"
                >{{ row.hours }}</span
              >
            </template>
            <template #empty>
              <ListNoResults
                v-if="search.trim()"
                :query="search"
                @clear="search = ''"
              />
              <span v-else>{{ $t('APPOINTMENTS_SETUP.NO_CALENDAR') }}</span>
            </template>
          </CompactTable>
          <p
            v-if="ready"
            role="status"
            class="m-0 text-body-main text-n-slate-11"
          >
            <span class="hidden md:inline">{{
              $t('CALENDAR_SETTINGS.SHOWING', {
                from: rows.length ? 1 : 0,
                to: rows.length,
                count: rows.length,
              })
            }}</span>
            <span class="md:hidden">{{
              $t('CALENDAR_SETTINGS.TOTAL', { count: rows.length })
            }}</span>
          </p>
        </div>
        <CalendarServices
          v-show="!selectedId && tab === 'services'"
          :services="services"
          :resources="resources"
          @updated="loadCatalog"
        />
        <div
          v-if="messagesVisited"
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
        <CalendarPeople
          ref="peopleEditor"
          class="hidden"
          hide-add
          :resources="[]"
          :agents="agents"
          :calendars="calendars"
          :connections="connections"
          :connecting="connectionBusy"
          :connection-error="connectionError"
          :google-configured="googleConfigured"
          @connect="connect"
          @updated="refresh"
        />
        <CalendarSettingsForm
          v-if="selected && selectedConnection"
          v-show="detailTab === 'settings'"
          :key="selected.id"
          ref="settingsEditor"
          :calendar="selected"
          :resources="ownPeople"
          :agents="agents"
          :connection="selectedConnection"
          :reconnect-required="!!calendarErrors[selectedConnection.id]"
          :busy="saving || connectionBusy"
          @dirty="dirty.settings = $event"
          @updated="refresh"
          @reconnect="connect"
          @disconnect="requestDisconnect(selected)"
          @toggle="toggleCalendar(selected)"
        />
        <div
          v-if="selectedForm"
          v-show="detailTab === 'collaborators'"
          class="flex flex-col gap-3"
        >
          <SettingsFieldSection
            align-top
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
            align-top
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
            router.push(
              accountScopedRoute(
                'settings_calendars',
                {},
                { tab: 'general', calendar: selectedId }
              )
            )
          "
        />
        <div
          v-if="selectedForm"
          v-show="detailTab === 'ai'"
          class="flex flex-col gap-3"
        >
          <SettingsFieldSection
            align-top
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
          <CalendarAssistantStatus
            :assistants="assistants"
            :calendar="selected"
            :enabled="selectedForm.ai_enabled"
          />
          <CalendarAITrial
            v-if="selected.ai_enabled && selected.is_enabled"
            :key="selected.id"
            :calendar-id="selected.id"
            :resources="ownPeople"
          />
        </div>
        <Dialog
          ref="disconnectDialog"
          compact
          body-scroll
          type="alert"
          :title="$t('APPOINTMENTS_SETUP.DISCONNECT_TITLE')"
          :description="
            $t('CALENDAR_SETTINGS.DISCONNECT_WARNING', {
              email: disconnectTarget?.email,
              calendars: disconnectNames,
              count: disconnectTarget?.future_appointments_count || 0,
            })
          "
          :confirm-button-label="$t('APPOINTMENTS_SETUP.DISCONNECT')"
          :is-loading="connectionBusy"
          @confirm="disconnect"
        >
          <p
            v-if="connectionError"
            role="alert"
            class="m-0 text-body-main text-n-ruby-11"
          >
            {{ connectionError }}
          </p>
        </Dialog>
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
