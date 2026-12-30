<script setup>
import { ref, watch } from 'vue';
import CaptainInboxesAPI from 'dashboard/api/captain/inboxes';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useAccount } from 'dashboard/composables/useAccount';
import SettingsFieldSection from 'dashboard/components-next/Settings/SettingsFieldSection.vue';
const props = defineProps({
  assistants: { type: Array, required: true },
  calendar: { type: Object, required: true },
  enabled: Boolean,
});
const { accountScopedRoute } = useAccount();
const inboxes = ref({});
const inboxError = ref(false);
const request = useAbortableRequest();
watch(
  () => props.assistants,
  async assistants => {
    inboxError.value = false;
    try {
      const results = await request.run(() =>
        Promise.all(
          assistants
            .filter(item => item.inbox_ids.length)
            .map(async assistant => {
              const { data } = await CaptainInboxesAPI.get({
                assistantId: assistant.id,
              });
              return [assistant.id, data.payload];
            })
        )
      );
      if (results) inboxes.value = Object.fromEntries(results);
    } catch {
      inboxError.value = true;
    }
  },
  { immediate: true }
);
const status = assistant => {
  if (!props.enabled || !props.calendar.is_enabled) return 'AI_CALENDAR_OFF';
  if (!assistant.inbox_ids.length) return 'AI_NO_INBOX';
  if (assistant.paused_reason) return 'AI_PAUSED';
  const config = assistant.config.appointments;
  if (!config?.enabled) return 'AI_ASSISTANT_OFF';
  if (
    config.calendar_connection_id !== props.calendar.calendar_connection_id ||
    config.calendar_id !== props.calendar.external_id
  )
    return 'AI_OTHER_CALENDAR';
  if (inboxError.value) return 'AI_STATUS_ERROR';
  if (!inboxes.value[assistant.id]) return 'AI_LOADING';
  if (!inboxes.value[assistant.id].some(inbox => inbox.appointments_enabled))
    return 'AI_INBOX_OFF';
  return 'AI_READY';
};
</script>

<template>
  <SettingsFieldSection align-top :label="$t('CALENDAR_SETTINGS.ASSISTANTS')">
    <p v-if="!assistants.length" class="m-0 text-body-main text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.NO_ASSISTANT') }}
    </p>
    <ul v-else class="m-0 flex list-none flex-col gap-3 p-0">
      <li
        v-for="assistant in assistants"
        :key="assistant.id"
        class="flex flex-col gap-1.5 text-body-main"
      >
        <span class="text-n-slate-12">{{ assistant.name }}</span>
        <span class="text-n-slate-11">{{
          $t(`CALENDAR_SETTINGS.${status(assistant)}`)
        }}</span>
        <RouterLink
          :to="
            accountScopedRoute(
              !assistant.inbox_ids.length
                ? 'captain_assistants_inboxes_index'
                : 'captain_assistants_settings_appointments_index',
              {
                assistantId: assistant.id,
              }
            )
          "
          class="ui-link self-start"
        >
          {{ $t('CALENDAR_SETTINGS.CONFIGURE_ASSISTANT') }}
        </RouterLink>
      </li>
    </ul>
  </SettingsFieldSection>
</template>
