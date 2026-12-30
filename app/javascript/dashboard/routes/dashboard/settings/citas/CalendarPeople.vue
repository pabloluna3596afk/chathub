<script setup>
import { computed, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import CalendarBooking, {
  CalendarResourcesAPI,
} from 'dashboard/api/integrations/calendarBooking';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';

const props = defineProps({
  agents: { type: Array, default: () => [] },
  hideAdd: Boolean,
  connecting: Boolean,
  connectionError: { type: String, default: '' },
  googleConfigured: { type: Boolean, default: true },
  resources: { type: Array, required: true },
  calendars: { type: Array, required: true },
  connections: { type: Array, required: true },
});
const emit = defineEmits(['updated', 'connect']);
const { t } = useI18n();
const dialog = ref(null);
const form = reactive({});
const busy = ref(false);
const error = ref('');
const more = ref(false);
const createCalendar = ref(true);
const requestId = ref('');
const kinds = computed(() =>
  ['team', 'external', 'place'].map(value => ({
    value,
    label: t(`APPOINTMENTS_SETUP.${value.toUpperCase()}`),
  }))
);
const selectedAgent = computed(() =>
  props.agents.find(agent => agent.id === form.user_id)
);
const calendarOptions = computed(() =>
  props.calendars
    .filter(
      item =>
        item.is_enabled &&
        (form.id || item.calendar_connection_id === form.connection_id)
    )
    .map(item => ({ value: item.id, label: item.summary }))
);
const connectionOptions = computed(() =>
  props.connections.map(item => ({ value: item.id, label: item.email }))
);
const valid = computed(
  () =>
    form.name?.trim() &&
    (form.kind !== 'external' ||
      (form.id && !form.phone_number) ||
      /^\+[1-9]\d{6,14}$/.test(form.phone_number)) &&
    (form.id ||
      (createCalendar.value
        ? form.connection_id
        : form.calendar_connection_calendar_id))
);
const open = record => {
  Object.keys(form).forEach(key => delete form[key]);
  Object.assign(
    form,
    record || {
      name: '',
      kind: 'external',
      phone_number: '',
      email: '',
      user_id: null,
      active: true,
      connection_id: props.connections[0]?.id,
      calendar_connection_calendar_id: props.calendars.find(
        item =>
          item.is_enabled &&
          item.calendar_connection_id === props.connections[0]?.id
      )?.id,
    }
  );
  more.value = false;
  createCalendar.value = !record;
  requestId.value = crypto.randomUUID();
  error.value = '';
  dialog.value.open();
};
const save = async () => {
  if (!valid.value || busy.value) return;
  busy.value = true;
  error.value = '';
  const attributes = {
    name: form.name.trim(),
    kind: form.kind,
    phone_number: form.phone_number || '',
    email: form.email || '',
    user_id: form.kind === 'team' ? form.user_id : null,
  };
  try {
    if (form.id) {
      await CalendarResourcesAPI.update(form.id, {
        ...attributes,
        active: form.active,
        calendar_connection_calendar_id: form.calendar_connection_calendar_id,
      });
    } else if (createCalendar.value) {
      await CalendarBooking.provisionResource({
        ...attributes,
        connection_id: form.connection_id,
        request_id: requestId.value,
      });
    } else {
      await CalendarResourcesAPI.create({
        ...attributes,
        calendar_connection_calendar_id: form.calendar_connection_calendar_id,
      });
    }
    dialog.value.close();
    emit('updated');
  } catch (exception) {
    error.value = t(
      exception.response?.data?.error === 'calendar_creation_pending'
        ? 'APPOINTMENTS_SETUP.PENDING_CALENDAR'
        : 'APPOINTMENTS_SETUP.SAVE_ERROR'
    );
  } finally {
    busy.value = false;
  }
};
defineExpose({ open });
</script>

<template>
  <div class="flex flex-col gap-3">
    <Button
      v-if="!hideAdd"
      type="button"
      intent="secondary"
      class="self-start"
      icon="i-lucide-plus"
      :label="$t('APPOINTMENTS_SETUP.ADD')"
      :disabled="!connections.length"
      @click="open(null)"
    />
    <p v-if="!resources.length" class="m-0 text-body-main text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.EMPTY_PEOPLE') }}
    </p>
    <div
      v-for="person in resources"
      :key="person.id"
      class="flex min-w-0 flex-wrap items-center gap-2"
    >
      <button
        type="button"
        class="flex min-w-0 flex-1 items-center gap-3 rounded-md px-2.5 py-1.5 text-start hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
        @click="open(person)"
      >
        <span
          v-if="person.kind === 'place'"
          class="i-lucide-building-2 size-5 shrink-0 text-n-slate-11"
          aria-hidden="true"
        />
        <Avatar
          v-else
          :name="person.name"
          :src="person.thumbnail || ''"
          :size="28"
          rounded-full
        />
        <span class="flex min-w-0 flex-col text-body-main"
          ><span class="break-words text-n-slate-12">{{ person.name }}</span
          ><span class="text-n-slate-11"
            >{{ $t(`APPOINTMENTS_SETUP.${person.kind.toUpperCase()}`) }} ·
            {{
              $t(
                person.active
                  ? 'APPOINTMENTS_SETUP.ACTIVE'
                  : 'APPOINTMENTS_SETUP.INACTIVE'
              )
            }}</span
          ></span
        >
        <span
          class="i-lucide-chevron-right ms-auto size-3.5 shrink-0 text-n-slate-11"
          aria-hidden="true"
        />
      </button>
      <slot name="schedule" :person="person" />
    </div>
    <Dialog
      ref="dialog"
      compact
      body-scroll
      width="md"
      :title="
        $t(
          form.id ? 'APPOINTMENTS_SETUP.EDIT_PERSON' : 'CALENDAR_SETTINGS.ADD',
          { name: form.name }
        )
      "
      :confirm-button-label="
        $t(form.id ? 'APPOINTMENTS_SETUP.SAVE' : 'APPOINTMENTS_SETUP.ADD')
      "
      :disable-confirm-button="!valid"
      :is-loading="busy"
      @confirm="save"
    >
      <div class="flex flex-col gap-3">
        <template v-if="!form.id">
          <div class="flex flex-col gap-1.5 text-body-main text-n-slate-12">
            <span class="font-medium">{{
              $t('CALENDAR_SETTINGS.CALENDAR_SOURCE')
            }}</span>
            <TabBar
              :tabs="[
                {
                  value: true,
                  label: $t('APPOINTMENTS_SETUP.CREATE_CALENDAR'),
                },
                {
                  value: false,
                  label: $t('APPOINTMENTS_SETUP.EXISTING_CALENDAR'),
                },
              ]"
              :group-label="$t('CALENDAR_SETTINGS.CALENDAR_SOURCE')"
              :initial-active-tab="createCalendar ? 0 : 1"
              @tab-changed="createCalendar = $event.value"
            />
          </div>
          <ComboBox
            v-if="connections.length"
            v-model="form.connection_id"
            :options="connectionOptions"
            :label="$t('CALENDAR_SETTINGS.GOOGLE_ACCOUNT')"
            :allow-deselect="false"
            @update:model-value="
              form.calendar_connection_calendar_id = calendarOptions[0]?.value
            "
          />
          <ComboBox
            v-if="!createCalendar"
            v-model="form.calendar_connection_calendar_id"
            :options="calendarOptions"
            :label="$t('APPOINTMENTS_SETUP.CALENDAR')"
            :allow-deselect="false"
          />
          <Button
            intent="secondary"
            class="self-start"
            :label="$t('CALENDAR_SETTINGS.CONNECT_ANOTHER')"
            :disabled="connecting || !googleConfigured"
            @click="emit('connect')"
          />
          <p
            v-if="!googleConfigured"
            role="status"
            class="m-0 text-body-main text-n-slate-11"
          >
            {{ $t('APPOINTMENTS_SETUP.GOOGLE_UNAVAILABLE') }}
          </p>
        </template>
        <p
          v-if="error || connectionError"
          role="alert"
          class="m-0 text-body-main text-n-ruby-11"
        >
          {{ error || connectionError }}
        </p>
        <div class="flex flex-col gap-1.5 text-body-main text-n-slate-12">
          <span class="font-medium">{{ $t('APPOINTMENTS_SETUP.TYPE') }}</span
          ><TabBar
            :tabs="kinds"
            :initial-active-tab="
              kinds.findIndex(item => item.value === form.kind)
            "
            :group-label="$t('APPOINTMENTS_SETUP.TYPE')"
            @tab-changed="form.kind = $event.value"
          />
        </div>
        <template v-if="form.kind === 'team'">
          <label class="flex flex-col gap-1.5 text-body-main text-n-slate-12"
            ><span class="font-medium">{{
              $t('APPOINTMENTS_SETUP.MEMBER')
            }}</span
            ><ComboBox
              v-model="form.user_id"
              chat-menu
              compact-rows
              show-thumbnails
              :options="
                agents.map(agent => ({
                  value: agent.id,
                  label: agent.name,
                  thumbnail: { name: agent.name, src: agent.thumbnail },
                }))
              "
              :placeholder="$t('APPOINTMENTS_SETUP.CHOOSE_MEMBER')"
              :aria-label="$t('APPOINTMENTS_SETUP.MEMBER')"
              @update:model-value="
                form.name = selectedAgent?.name || form.name
              "
          /></label>
        </template>
        <Input
          v-model="form.name"
          :label="$t('APPOINTMENTS_SETUP.NAME')"
          :disabled="busy"
        />
        <Input
          v-if="form.kind === 'external'"
          v-model="form.phone_number"
          :label="$t('APPOINTMENTS_SETUP.PHONE')"
          :help="$t('APPOINTMENTS_SETUP.PHONE_HELP')"
          type="tel"
          :disabled="busy"
        />
        <p v-if="!form.id" class="m-0 text-xs text-n-slate-11">
          {{ $t('APPOINTMENTS_SETUP.CREATE_HINT') }}
        </p>
        <Button
          type="button"
          intent="link"
          class="self-start"
          :label="$t('APPOINTMENTS_SETUP.MORE')"
          :aria-expanded="more"
          @click="more = !more"
        />
        <template v-if="more">
          <ComboBox
            v-if="form.id"
            v-model="form.calendar_connection_calendar_id"
            :options="calendarOptions"
            :label="$t('APPOINTMENTS_SETUP.CALENDAR')"
            :allow-deselect="false"
          />
          <Input
            v-model="form.email"
            :label="$t('APPOINTMENTS_SETUP.EMAIL')"
            type="email"
          />
          <label
            v-if="form.id"
            class="flex items-center gap-2 text-body-main text-n-slate-12"
            ><Checkbox v-model="form.active" />{{
              $t('APPOINTMENTS_SETUP.ACTIVE')
            }}</label
          >
          <p
            v-if="form.future_appointments_count"
            class="m-0 text-xs text-n-slate-11"
          >
            {{
              $t('APPOINTMENTS_SETUP.FUTURE', {
                count: form.future_appointments_count,
              })
            }}
          </p>
        </template>
      </div>
    </Dialog>
  </div>
</template>
