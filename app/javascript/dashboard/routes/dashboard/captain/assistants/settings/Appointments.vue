<script setup>
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import SettingsPageLayout from 'dashboard/components-next/captain/pageComponents/assistant/settings/SettingsPageLayout.vue';
const { t } = useI18n();
const { accountScopedRoute } = useAccount();
const route = useRoute();
</script>

<template>
  <SettingsPageLayout
    :heading="t('CAPTAIN.ASSISTANTS.SETTINGS.APPOINTMENTS.TITLE')"
    :description="t('CAPTAIN.ASSISTANTS.SETTINGS.APPOINTMENTS.DESCRIPTION')"
  >
    <RouterLink
      :to="{
        ...accountScopedRoute('settings_calendars'),
        query: { tab: 'agente', assistant: route.params.assistantId },
      }"
      class="ui-link self-start"
    >
      {{ $t('APPOINTMENTS_SETUP.SETTINGS_LINK') }}
    </RouterLink>
  </SettingsPageLayout>
</template>
