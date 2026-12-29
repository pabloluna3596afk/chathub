<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import CalendarAPI from 'dashboard/api/integrations/calendar';
import Button from 'dashboard/components-next/button/Button.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import { calendarDisplayName } from 'dashboard/helper/calendarLabels';

const props = defineProps({ state: { type: Object, required: true } });
const emit = defineEmits(['updated', 'retry']);
const { t } = useI18n();
const connections = computed(() => props.state.connections);
const configured = computed(() => props.state.configured);
const calendars = computed(() =>
  Object.fromEntries(
    connections.value.map(connection => [
      connection.id,
      props.state.calendars.filter(
        calendar => calendar.connection.id === connection.id
      ),
    ])
  )
);
const loading = computed(() => props.state.loading);
const listErrors = computed(() => props.state.errors);
const needsRepair = computed(() =>
  Object.values(listErrors.value).some(Boolean)
);
const busy = ref(false);
const error = ref('');
const target = ref(null);
const confirm = ref(null);
const filters = ref({});
const filteredCalendars = connectionId => {
  const query = (filters.value[connectionId] || '').trim().toLowerCase();
  return [...(calendars.value[connectionId] || [])]
    .filter(calendar =>
      `${calendar.summary} ${calendarDisplayName(calendar, t)}`
        .toLowerCase()
        .includes(query)
    )
    .sort(
      (first, second) =>
        Number(second.enabled) - Number(first.enabled) ||
        first.summary.localeCompare(second.summary)
    );
};
const connect = async () => {
  busy.value = true;
  try {
    const { data } = await CalendarAPI.startOAuth();
    window.location.assign(data.url);
  } catch {
    error.value = t('APPOINTMENTS_SETUP.ERROR');
    busy.value = false;
  }
};
const toggle = async (connection, calendar, enabled) => {
  busy.value = true;
  error.value = '';
  try {
    await CalendarAPI.updateCalendars(connection.id, [
      {
        external_id: calendar.id,
        summary: calendar.summary,
        is_enabled: enabled,
      },
    ]);
    emit('updated');
  } catch {
    error.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } finally {
    busy.value = false;
  }
};
const disconnect = async () => {
  busy.value = true;
  try {
    await CalendarAPI.disconnect(target.value.id);
    confirm.value.close();
    emit('updated');
  } catch {
    error.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } finally {
    busy.value = false;
  }
};
</script>

<template>
  <div class="flex min-w-0 flex-col gap-3 text-body-main">
    <p class="m-0 text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.GOOGLE_HELP') }}
    </p>
    <p class="m-0 text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.GOOGLE_PERMISSION') }}
    </p>
    <Spinner v-if="loading" />
    <div
      v-if="error"
      role="alert"
      class="flex flex-wrap items-center gap-2 text-n-ruby-11"
    >
      {{ error }}
      <Button
        type="button"
        intent="secondary"
        :label="$t('APPOINTMENTS_SETUP.RETRY')"
        @click="emit('retry')"
      />
    </div>
    <template v-if="!loading">
      <p v-if="!configured" class="m-0 text-n-amber-11">
        {{ $t('APPOINTMENTS_SETUP.GOOGLE_UNAVAILABLE') }}
      </p>
      <div
        v-for="connection in connections"
        :key="connection.id"
        class="flex flex-col gap-3"
      >
        <div class="flex flex-wrap items-center justify-between gap-2">
          <span class="break-all text-n-slate-12">{{ connection.email }}</span>
          <Button
            type="button"
            intent="tertiary"
            :label="$t('APPOINTMENTS_SETUP.DISCONNECT')"
            @click="
              target = connection;
              confirm.open();
            "
          />
        </div>
        <div
          v-if="listErrors[connection.id]"
          role="alert"
          class="flex flex-wrap items-center gap-2 text-n-ruby-11"
        >
          <p class="m-0 basis-full">
            {{
              $t(
                listErrors[connection.id] === 'authorization'
                  ? 'APPOINTMENTS_SETUP.CONNECTION_PERMISSION'
                  : 'APPOINTMENTS_SETUP.CONNECTION_TEMPORARY'
              )
            }}
          </p>
          <Button
            type="button"
            intent="primary"
            :label="$t('APPOINTMENTS_SETUP.RECONNECT')"
            :disabled="busy || !configured"
            @click="connect"
          />
          <Button
            type="button"
            intent="secondary"
            :label="$t('APPOINTMENTS_SETUP.RETRY')"
            @click="emit('retry')"
          />
        </div>
        <SearchInput
          v-if="
            !listErrors[connection.id] && calendars[connection.id]?.length > 5
          "
          v-model="filters[connection.id]"
          size="sm"
          :placeholder="$t('INTEGRATION_SETTINGS.CALENDARS.SEARCH_CALENDARS')"
          :aria-label="$t('INTEGRATION_SETTINGS.CALENDARS.SEARCH_CALENDARS')"
        />
        <label
          v-for="calendar in listErrors[connection.id]
            ? []
            : filteredCalendars(connection.id)"
          :key="calendar.id"
          class="flex items-center justify-between gap-3 text-n-slate-12"
        >
          <span class="min-w-0 break-words">{{
            calendarDisplayName(calendar, t)
          }}</span>
          <Switch
            :model-value="calendar.enabled"
            :disabled="busy"
            :aria-label="calendarDisplayName(calendar, t)"
            @update:model-value="toggle(connection, calendar, $event)"
          />
        </label>
      </div>
      <Button
        v-if="!needsRepair"
        type="button"
        intent="primary"
        class="self-start"
        :label="$t('APPOINTMENTS_SETUP.CONNECT')"
        :disabled="!configured"
        :is-loading="busy"
        @click="connect"
      />
    </template>
    <Dialog
      ref="confirm"
      compact
      body-scroll
      type="alert"
      :title="$t('APPOINTMENTS_SETUP.DISCONNECT_TITLE')"
      :description="`${$t('APPOINTMENTS_SETUP.DISCONNECT_HELP')} ${$t('APPOINTMENTS_SETUP.FUTURE', { count: target?.future_appointments_count || 0 })}`"
      :confirm-button-label="$t('APPOINTMENTS_SETUP.DISCONNECT')"
      :is-loading="busy"
      @confirm="disconnect"
    />
  </div>
</template>
