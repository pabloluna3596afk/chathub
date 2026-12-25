<script setup>
import { ref, computed, onMounted } from 'vue';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import { picoSearch } from '@chatwoot/pico-search';

import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import PanelIaStateLegend from 'dashboard/components-next/PanelIa/PanelIaStateLegend.vue';
import AgentBotModal from './components/AgentBotModal.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

const MODAL_TYPES = {
  CREATE: 'create',
  EDIT: 'edit',
};

const store = useStore();
const { t } = useI18n();

const agentBots = useMapGetter('agentBots/getBots');
const uiFlags = useMapGetter('agentBots/getUIFlags');

const selectedBot = ref({});
const searchQuery = ref('');
const loading = ref({});
const modalType = ref(MODAL_TYPES.CREATE);
const agentBotModalRef = ref(null);
const agentBotDeleteDialogRef = ref(null);

const columns = computed(() => [
  { key: 'name', label: t('AGENT_BOTS.LIST.TABLE_HEADER.DETAILS') },
  {
    key: 'description',
    label: t('ATTRIBUTES_MGMT.LIST.TABLE_HEADER.DESCRIPTION'),
  },
  {
    key: 'url',
    label: t('AGENT_BOTS.LIST.TABLE_HEADER.URL'),
    value: row => row.outgoing_url || row.bot_config?.webhook_url,
  },
]);
const rowActions = bot =>
  bot.system_bot
    ? []
    : [
        {
          action: 'edit',
          label: t('AGENT_BOTS.EDIT.BUTTON_TEXT'),
          icon: 'i-lucide-pencil',
          disabled: !!loading.value[bot.id],
        },
        {
          action: 'delete',
          label: t('AGENT_BOTS.DELETE.BUTTON_TEXT'),
          icon: 'i-lucide-trash',
          disabled: !!loading.value[bot.id],
        },
      ];
const selectedBotName = computed(() => selectedBot.value?.name || '');

const filteredAgentBots = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return agentBots.value;
  return picoSearch(agentBots.value, query, ['name', 'description']);
});

const openAddModal = () => {
  modalType.value = MODAL_TYPES.CREATE;
  selectedBot.value = {};
  agentBotModalRef.value.dialogRef.open();
};

const openEditModal = bot => {
  modalType.value = MODAL_TYPES.EDIT;
  selectedBot.value = bot;
  agentBotModalRef.value.dialogRef.open();
};

const openDeletePopup = bot => {
  selectedBot.value = bot;
  agentBotDeleteDialogRef.value.open();
};

const deleteAgentBot = async id => {
  try {
    await store.dispatch('agentBots/delete', id);
    useAlert(t('AGENT_BOTS.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('AGENT_BOTS.DELETE.API.ERROR_MESSAGE'));
  } finally {
    loading.value[id] = false;
    selectedBot.value = {};
  }
};

const confirmDeletion = () => {
  loading.value[selectedBot.value.id] = true;
  deleteAgentBot(selectedBot.value.id);
  agentBotDeleteDialogRef.value.close();
};

onMounted(() => {
  store.dispatch('agentBots/get');
});
const handleAction = ({ row, action }) => {
  if (action === 'edit') openEditModal(row);
  if (action === 'delete') openDeletePopup(row);
};
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.isFetching"
    :loading-message="t('AGENT_BOTS.LIST.LOADING')"
    :no-records-found="!agentBots.length"
    :no-records-message="t('AGENT_BOTS.LIST.404')"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        :title="t('AGENT_BOTS.HEADER')"
        :description="t('AGENT_BOTS.DESCRIPTION')"
        :link-text="t('AGENT_BOTS.LEARN_MORE')"
        :search-placeholder="t('AGENT_BOTS.SEARCH_PLACEHOLDER')"
        :count="filteredAgentBots.length"
        :total-label="
          agentBots.length
            ? $t('AGENT_BOTS.COUNT', { n: agentBots.length })
            : ''
        "
        feature-name="agent_bots"
      >
        <template #actions>
          <SettingsHeaderAction
            :label="$t('AGENT_BOTS.ADD.TITLE')"
            @click="openAddModal"
          />
        </template>
      </BaseSettingsHeader>
      <PanelIaStateLegend class="mt-3" />
    </template>
    <template #loading>
      <CompactTable
        is-loading
        :label="$t('AGENT_BOTS.HEADER')"
        :columns="columns"
      />
    </template>
    <template #body>
      <CompactTable
        :label="$t('AGENT_BOTS.HEADER')"
        :columns="columns"
        :rows="filteredAgentBots"
        :row-actions="rowActions"
        :empty-message="t('AGENT_BOTS.LIST.404')"
        @action="handleAction"
      >
        <template v-if="searchQuery.trim()" #empty>
          <ListNoResults :query="searchQuery" @clear="searchQuery = ''" />
        </template>
        <template #leading="{ row, size }">
          <Avatar :name="row.name || ''" :src="row.thumbnail" :size="size" />
        </template>
        <template #title-note="{ row }">
          <span v-if="row.system_bot" class="text-xs text-n-slate-11">{{
            $t('AGENT_BOTS.GLOBAL_BOT_BADGE')
          }}</span>
        </template>
        <template #meta="{ row }">
          {{ row.description }} &middot;
          {{ row.outgoing_url || row.bot_config?.webhook_url }}
        </template>
        <template #trailing="{ row }">
          <span v-if="row.system_bot">{{
            $t('AGENT_BOTS.GLOBAL_BOT_BADGE')
          }}</span>
        </template>
      </CompactTable>
    </template>

    <AgentBotModal
      ref="agentBotModalRef"
      :type="modalType"
      :selected-bot="selectedBot"
    />

    <Dialog
      ref="agentBotDeleteDialogRef"
      type="alert"
      :title="t('AGENT_BOTS.DELETE.CONFIRM.TITLE')"
      :description="
        t('AGENT_BOTS.DELETE.CONFIRM.MESSAGE', { name: selectedBotName })
      "
      :is-loading="uiFlags.isDeleting"
      :confirm-button-label="t('AGENT_BOTS.DELETE.CONFIRM.YES')"
      :cancel-button-label="t('AGENT_BOTS.DELETE.CONFIRM.NO')"
      @confirm="confirmDeletion"
    />
  </SettingsLayout>
</template>
