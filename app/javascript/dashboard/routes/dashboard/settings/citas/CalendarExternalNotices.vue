<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import CalendarBooking from 'dashboard/api/integrations/calendarBooking';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import ToggleSwitch from 'dashboard/components-next/switch/Switch.vue';
import TimeField from 'dashboard/components-next/time-field/TimeField.vue';

const emit = defineEmits(['updated']);
const { t } = useI18n();
const { timezoneLabel } = useCalendarTime();
const dialog = ref(null);
const resource = ref(null);
const data = ref(null);
const error = ref('');
const saving = ref(false);
const saved = ref(false);
const request = useAbortableRequest();
const settingKeys = [
  'external_notices_enabled',
  'external_paid_templates',
  'external_daily_agenda',
];
const settings = computed(() => data.value?.settings || {});
const dailyTime = computed(() => {
  const minute = settings.value.external_daily_agenda_minute;
  return `${String(Math.floor(minute / 60)).padStart(2, '0')}:${String(minute % 60).padStart(2, '0')}`;
});
const load = async () => {
  error.value = '';
  try {
    const response = await request.run(signal =>
      CalendarBooking.externalNotices(resource.value.id, { signal })
    );
    if (response) data.value = response.data;
  } catch {
    error.value = t('APPOINTMENTS_SETUP.ERROR');
  }
};
const open = person => {
  resource.value = person;
  data.value = null;
  saved.value = false;
  dialog.value.open();
  load();
};
const save = async change => {
  error.value = '';
  saved.value = false;
  saving.value = true;
  try {
    const response = await CalendarBooking.updateExternalNotices(
      resource.value.id,
      change
    );
    data.value = response.data;
    saved.value = true;
    emit('updated');
  } catch {
    error.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } finally {
    saving.value = false;
  }
};
const saveTime = value => {
  const [hour, minute] = value.split(':').map(Number);
  save({ external_daily_agenda_minute: hour * 60 + minute });
};
const previewBody = draft => {
  const body = draft.components.find(part => part.type === 'BODY');
  const values = body.example.body_text[0];
  return body.text.replace(/\{\{(\d+)\}\}/g, (_token, position) =>
    Number(position) === 1 ? resource.value.name : values[Number(position) - 1]
  );
};
defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialog"
    compact
    body-scroll
    width="lg"
    :title="
      $t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.TITLE', { name: resource?.name })
    "
    :show-confirm-button="false"
    :cancel-button-label="$t('APPOINTMENTS_SETUP.CLOSE')"
    :is-loading="saving"
    @close="request.abort()"
  >
    <div
      class="flex min-w-0 flex-col gap-3"
      data-testid="calendar-external-notices"
    >
      <p
        v-if="request.isPending.value"
        role="status"
        class="m-0 text-body-main text-n-slate-11"
      >
        {{ $t('APPOINTMENTS_SETUP.LOADING') }}
      </p>
      <p v-if="error" role="alert" class="m-0 text-body-main text-n-ruby-11">
        {{ error }}
      </p>
      <Button
        v-if="!data && !request.isPending.value"
        intent="secondary"
        class="self-start"
        :label="$t('APPOINTMENTS_SETUP.RETRY')"
        @click="load"
      />
      <template v-if="data">
        <p class="m-0 text-body-main text-n-slate-11">
          {{
            resource.phone_number ||
            $t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.NO_PHONE')
          }}
        </p>
        <ComboBox
          :model-value="settings.external_inbox_id"
          :options="
            data.inboxes.map(inbox => ({ value: inbox.id, label: inbox.name }))
          "
          :label="$t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.INBOX')"
          :disabled="saving || settings.external_notices_enabled"
          allow-deselect
          @update:model-value="save({ external_inbox_id: $event || null })"
        />
        <p
          v-if="!data.inboxes.length"
          class="m-0 text-body-main text-n-slate-11"
        >
          {{ $t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.NO_INBOX') }}
        </p>
        <p
          class="m-0 rounded-lg bg-n-alpha-1 p-3.5 text-body-main text-n-slate-11"
        >
          {{ data.cost_notice }}
        </p>
        <label
          v-for="key in settingKeys"
          :key="key"
          class="flex items-center justify-between gap-3 text-body-main text-n-slate-12"
        >
          <span>{{
            $t(`APPOINTMENTS_SETUP.EXTERNAL_NOTICES.${key.toUpperCase()}`)
          }}</span>
          <ToggleSwitch
            :model-value="settings[key]"
            :aria-label="
              $t(`APPOINTMENTS_SETUP.EXTERNAL_NOTICES.${key.toUpperCase()}`)
            "
            :disabled="
              saving ||
              (key === 'external_notices_enabled' &&
                (!settings.external_inbox_id ||
                  !resource.phone_number ||
                  !resource.active))
            "
            @update:model-value="save({ [key]: $event })"
          />
        </label>
        <TimeField
          :model-value="dailyTime"
          :label="$t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.HOUR')"
          :disabled="saving"
          @update:model-value="saveTime"
        />
        <p class="m-0 text-xs text-n-slate-11">
          {{
            $t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.TIMEZONE', {
              zone: timezoneLabel,
            })
          }}
        </p>
        <p
          v-if="saving || saved"
          role="status"
          class="m-0 text-xs text-n-slate-11"
        >
          {{
            $t(
              saving
                ? 'APPOINTMENTS_SETUP.EXTERNAL_NOTICES.SAVING'
                : 'APPOINTMENTS_SETUP.EXTERNAL_NOTICES.SAVED'
            )
          }}
        </p>
        <p class="m-0 text-body-main text-n-slate-11">
          {{ $t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.DECLINE_HELP') }}
        </p>
        <p class="m-0 text-xs text-n-slate-11">
          {{ $t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.DRAFT_HELP') }}
        </p>
        <section
          v-for="draft in data.drafts"
          :key="draft.name"
          class="flex flex-col gap-1.5 rounded-lg bg-n-alpha-1 p-3.5"
        >
          <div class="flex flex-wrap items-center justify-between gap-2">
            <h3 class="m-0 text-heading-3 text-n-slate-12">
              {{
                $t(
                  `APPOINTMENTS_SETUP.EXTERNAL_NOTICES.KIND_${draft.kind.toUpperCase()}`
                )
              }}
            </h3>
            <span class="text-xs text-n-slate-11">{{
              $t(`APPOINTMENTS_SETUP.EXTERNAL_NOTICES.STATUS_${draft.status}`)
            }}</span>
          </div>
          <p
            class="m-0 whitespace-pre-line break-words text-body-main text-n-slate-12"
          >
            {{ previewBody(draft) }}
          </p>
          <div
            v-for="part in draft.components.filter(
              component => component.type === 'BUTTONS'
            )"
            :key="part.type"
            class="flex flex-wrap gap-2"
          >
            <span
              v-for="button in part.buttons"
              :key="button.text"
              class="rounded-md bg-n-background px-3 py-1.5 text-body-main text-n-slate-11"
              >{{ button.text }}</span
            >
          </div>
        </section>
      </template>
    </div>
  </Dialog>
</template>
