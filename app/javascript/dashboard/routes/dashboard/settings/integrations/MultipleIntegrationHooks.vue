<script setup>
import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useIntegrationHook } from 'dashboard/composables/useIntegrationHook';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import { useI18n } from 'vue-i18n';
import BaseSettingsHeader from 'dashboard/routes/dashboard/settings/components/BaseSettingsHeader.vue';
import SettingsHeaderAction from 'dashboard/routes/dashboard/settings/components/SettingsHeaderAction.vue';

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
      hook.settings[property] ? hook.settings[property] : ''
    ),
  }));
});

const inboxName = hook => (hook.inbox ? hook.inbox.name : '');
const searchHooks = (items, query) => {
  const lowerQuery = query.toLocaleLowerCase();
  return items.filter(hook =>
    [...hook.properties, inboxName(hook)].some(value =>
      String(value).toLocaleLowerCase().includes(lowerQuery)
    )
  );
};

const columns = computed(() => {
  const result = (integration.value.visible_properties || []).map(
    (property, index) => ({
      key: property,
      sortKey: property,
      priority: index === 0 ? 'essential' : 'useful',
      minWidth: 14,
      name: true,
      subtitle: index > 0,
      label: property,
      value: row => row.properties[index],
    })
  );
  if (isHookTypeInbox.value)
    result.push({
      key: 'inbox',
      priority: 'useful',
      minWidth: 12,
      maxWidth: 20,
      name: true,
      subtitle: true,
      sortKey: 'inbox',
      label: t('INTEGRATION_APPS.LIST.INBOX'),
      value: inboxName,
      filter: {
        value: inboxName,
        options: [...new Set(hooks.value.map(inboxName))].map(name => ({
          value: name,
          label: name,
        })),
      },
    });
  if (!result.length)
    result.push({
      key: 'name',
      priority: 'essential',
      minWidth: 14,
      name: true,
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
      :title="integration.name || ''"
      :description="
        $t(
          `INTEGRATION_APPS.SIDEBAR_DESCRIPTION.${integration.name.toUpperCase()}`,
          { installationName: globalConfig.installationName }
        )
      "
      :feature-name="integrationId"
      :back-button-label="$t('INTEGRATION_SETTINGS.HEADER')"
    >
      <template #actions>
        <SettingsHeaderAction
          v-if="showAddButton"
          :label="$t('INTEGRATION_APPS.ADD_BUTTON')"
          @click="$emit('add')"
        />
      </template>
    </BaseSettingsHeader>
    <ListTable
      :search="searchHooks"
      :search-placeholder="$t('INTEGRATION_APPS.SEARCH_PLACEHOLDER')"
      :count-label="count => t('INTEGRATION_APPS.COUNT', { n: count })"
      :state-key="integrationId"
      :empty-message="
        $t('INTEGRATION_APPS.NO_HOOK_CONFIGURED', {
          integrationId: integration.id,
        })
      "
      :label="integration.name"
      :columns="columns"
      :rows="hooks"
      :row-label="rowLabel"
      :row-actions="rowActions"
      @action="({ row }) => $emit('delete', row)"
    >
      <template #title="{ row }">{{ rowLabel(row) }}</template>
      <template #meta="{ row }">
        {{
          columns
            .slice(1)
            .map(column => column.value(row))
            .filter(Boolean)
            .join(' / ')
        }}
      </template>
    </ListTable>
  </div>
</template>
