<script setup>
import { computed } from 'vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import Avatar from 'next/avatar/Avatar.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  hideSubmit: { type: Boolean, default: false },
  agentList: {
    type: Array,
    default: () => [],
  },
  selectedAgents: {
    type: Array,
    default: () => [],
  },
  updateSelectedAgents: {
    type: Function,
    default: () => {},
  },
  isWorking: {
    type: Boolean,
    default: false,
  },
  submitButtonText: {
    type: String,
    default: '',
  },
});

const { t } = useI18n();

const selectedAgentCount = computed(() => props.selectedAgents.length);

const allAgentsSelected = computed(
  () =>
    props.selectedAgents.length === props.agentList.length &&
    props.agentList.length > 0
);

const disableSubmitButton = computed(() => selectedAgentCount.value === 0);

const isAgentSelected = agentId => {
  return props.selectedAgents.includes(agentId);
};

const handleSelectAgent = agentId => {
  const shouldRemove = isAgentSelected(agentId);

  let result = [];
  if (shouldRemove) {
    result = props.selectedAgents.filter(item => item !== agentId);
  } else {
    result = [...props.selectedAgents, agentId];
  }

  props.updateSelectedAgents(result);
};

const toggleSelectAll = () => {
  if (allAgentsSelected.value) {
    props.updateSelectedAgents([]);
  } else {
    const result = props.agentList.map(item => item.id);
    props.updateSelectedAgents(result);
  }
};

const columns = computed(() => [
  { key: 'name', sortKey: 'name', label: t('TEAMS_SETTINGS.AGENTS.AGENT') },
  { key: 'email', sortKey: 'email', label: t('TEAMS_SETTINGS.AGENTS.EMAIL') },
]);
</script>

<template>
  <label
    v-if="agentList.length"
    class="mb-2 flex items-center gap-2 text-ctl text-n-slate-11 md:hidden"
  >
    <Checkbox
      :model-value="allAgentsSelected"
      :indeterminate="selectedAgentCount > 0 && !allAgentsSelected"
      :aria-label="$t('TEAMS_SETTINGS.AGENTS.SELECT_ALL')"
      @change="toggleSelectAll"
    />
    {{ $t('TEAMS_SETTINGS.AGENTS.SELECT_ALL') }}
  </label>
  <CompactTable
    local-sort
    :label="$t('TEAMS_SETTINGS.AGENTS.AGENT')"
    :columns="columns"
    :rows="agentList"
    selectable
    :selected-ids="selectedAgents"
    :select-all-label="$t('TEAMS_SETTINGS.AGENTS.SELECT_ALL')"
    :select-label="
      agent => $t('GENERAL.ACCESSIBILITY.SELECT_AGENT', { name: agent.name })
    "
    @toggle-row="({ id }) => handleSelectAgent(id)"
    @toggle-all="toggleSelectAll"
  >
    <template #leading="{ row: agent }">
      <Avatar
        :src="agent.thumbnail"
        :name="agent.name"
        :status="agent.availability_status"
        :size="24"
        hide-offline-status
        rounded-full
        class="flex-shrink-0"
      />
    </template>
    <template #meta="{ row: agent }">{{ agent.email || '---' }}</template>
  </CompactTable>

  <div
    class="sticky bottom-0 py-4 z-20 flex items-center justify-between bg-n-surface-1 border-t border-n-weak"
  >
    <p class="text-body-main text-n-slate-11 mb-0">
      {{
        $t('TEAMS_SETTINGS.AGENTS.SELECTED_COUNT', {
          selected: selectedAgents.length,
          total: agentList.length,
        })
      }}
    </p>
    <NextButton
      v-if="!hideSubmit"
      type="submit"
      :label="submitButtonText"
      :disabled="disableSubmitButton"
      :is-loading="isWorking"
    />
  </div>
</template>
