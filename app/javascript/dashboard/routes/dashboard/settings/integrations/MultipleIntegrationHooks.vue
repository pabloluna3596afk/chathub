<script setup>
import { ref, computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useIntegrationHook } from 'dashboard/composables/useIntegrationHook';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import { useI18n } from 'vue-i18n';
import BaseSettingsHeader from 'dashboard/routes/dashboard/settings/components/BaseSettingsHeader.vue';
import SettingsHeaderAction from 'dashboard/routes/dashboard/settings/components/SettingsHeaderAction.vue';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';

const props = defineProps({
  integrationId: {
    type: String,
    required: true,
  },
  showAddButton: {
    type: Boolean,
    default: false,
  },
});

defineEmits(['delete', 'add']);
const { t } = useI18n();

const { integration, isHookTypeInbox, hasConnectedHooks } = useIntegrationHook(
  props.integrationId
);

const globalConfig = useMapGetter('globalConfig/get');
const searchQuery = ref('');

const hooks = computed(() => {
  if (!hasConnectedHooks.value) {
    return [];
  }
  const { hooks: integrationHooks } = integration.value;
  const visibleProperties = integration.value.visible_properties || [];
  return integrationHooks.map(hook => ({
    ...hook,
    id: hook.id,
    properties: visibleProperties.map(property =>
      hook.settings[property] ? hook.settings[property] : '--'
    ),
  }));
});

const filteredHooks = computed(() => {
  const query = searchQuery.value?.trim() || '';
  if (!query) return hooks.value;
  const lowerQuery = query.toLowerCase();
  return (
    hooks.value?.filter(hook =>
      hook.properties?.some(prop => prop?.toLowerCase().includes(lowerQuery))
    ) || []
  );
});

const inboxName = hook => (hook.inbox ? hook.inbox.name : '');
const columns = computed(() => {
  const result = (integration.value.visible_properties || []).map(
    (property, index) => ({
      key: property,
      label: property,
      value: row => row.properties[index],
    })
  );
  if (isHookTypeInbox.value)
    result.push({
      key: 'inbox',
      sortKey: 'inbox',
      label: t('INTEGRATION_APPS.LIST.INBOX'),
      value: inboxName,
    });
  if (!result.length)
    result.push({
      key: 'name',
      label: integration.value.name,
      value: () => integration.value.name,
    });
  return result;
});
const rowLabel = row => String(columns.value[0].value(row));
const rowActions = () => [
  {
    action: 'delete',
    label: t('INTEGRATION_APPS.LIST.DELETE.BUTTON_TEXT'),
    icon: 'i-lucide-trash',
  },
];
</script>

<template>
  <div v-overlay-scrollbar class="flex flex-col flex-1 gap-4 overflow-auto">
    <BaseSettingsHeader
      v-model:search-query="searchQuery"
      :title="integration.name || ''"
      :description="
        $t(
          `INTEGRATION_APPS.SIDEBAR_DESCRIPTION.${integration.name.toUpperCase()}`,
          { installationName: globalConfig.installationName }
        )
      "
      :feature-name="integrationId"
      :back-button-label="$t('INTEGRATION_SETTINGS.HEADER')"
      :search-placeholder="$t('INTEGRATION_APPS.SEARCH_PLACEHOLDER')"
      :count="filteredHooks.length"
      :total-label="
        hooks.length ? $t('INTEGRATION_APPS.COUNT', { n: hooks.length }) : ''
      "
    >
      <template #actions>
        <SettingsHeaderAction
          v-if="showAddButton"
          :label="$t('INTEGRATION_APPS.ADD_BUTTON')"
          @click="$emit('add')"
        />
      </template>
    </BaseSettingsHeader>
    <div class="w-full">
      <CompactTable
        v-if="hasConnectedHooks"
        local-sort
        :label="integration.name"
        :columns="columns"
        :rows="filteredHooks"
        :row-label="rowLabel"
        :row-actions="rowActions"
        @action="({ row }) => $emit('delete', row)"
      >
        <template v-if="searchQuery.trim()" #empty>
          <ListNoResults :query="searchQuery" @clear="searchQuery = ''" />
        </template>
        <template #title="{ row }">{{ rowLabel(row) }}</template>
        <template #meta="{ row }">
          {{ row.properties.join(' / ')
          }}<span v-if="isHookTypeInbox"> &middot; {{ inboxName(row) }}</span>
        </template>
      </CompactTable>
      <p v-else class="flex flex-col items-center justify-center h-full">
        {{
          $t('INTEGRATION_APPS.NO_HOOK_CONFIGURED', {
            integrationId: integration.id,
          })
        }}
      </p>
    </div>
  </div>
</template>
