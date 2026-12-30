<script setup>
import { computed, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useFunctionGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { providePageSave } from 'dashboard/composables/usePageSave';
import SaveBar from 'dashboard/components-next/SaveBar.vue';

const route = useRoute();
const { uiSettings, updateUISettings } = useUISettings();
const pageSave = providePageSave();
const assistant = useFunctionGetter(
  'captainAssistants/getRecord',
  computed(() => Number(route.params.assistantId))
);
const isSettings = to =>
  String(to.name).startsWith('captain_assistants_settings_') ||
  [
    'captain_assistants_guidelines_index',
    'captain_assistants_guardrails_index',
  ].includes(to.name);
const editingSettings = computed(() => isSettings(route));
const allowNavigation = to =>
  isSettings(to) &&
  to.params.assistantId === route.params.assistantId &&
  to.params.accountId === route.params.accountId;

watch(
  () => route.params.assistantId,
  newAssistantId => {
    if (
      newAssistantId &&
      newAssistantId !== String(uiSettings.value.last_active_assistant_id)
    ) {
      updateUISettings({
        last_active_assistant_id: Number(newAssistantId),
      });
    }
  }
);
</script>

<template>
  <div class="flex flex-col w-full h-full min-h-0">
    <section class="flex flex-1 min-h-0 px-0 overflow-hidden bg-n-surface-1">
      <router-view v-slot="{ Component }">
        <KeepAlive
          v-if="editingSettings"
          :key="`${route.params.accountId}:${route.params.assistantId}`"
        >
          <component
            :is="Component"
            v-if="assistant?.id"
            :key="`${route.params.assistantId}:${route.name}`"
          />
        </KeepAlive>
        <component :is="Component" v-else />
      </router-view>
    </section>
    <SaveBar
      v-if="editingSettings"
      :has-changes="pageSave.hasChanges.value"
      :saving="pageSave.saving.value"
      :failed-sections="pageSave.error.value"
      :allow-navigation="allowNavigation"
      @save="pageSave.save"
      @discard="pageSave.discard"
    />
  </div>
</template>
