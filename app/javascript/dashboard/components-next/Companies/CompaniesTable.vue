<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { useExactTimestamp } from 'shared/composables/useExactTimestamp';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';

defineProps({
  companies: { type: Array, default: () => [] },
  total: { type: Number, default: 0 },
  unfilteredTotal: { type: Number, default: null },
  isLoading: { type: Boolean, default: false },
  isUpdating: { type: Boolean, default: false },
});
const emit = defineEmits(['showCompany']);
const state = defineModel('state', { type: Object, required: true });

const { t, locale } = useI18n();
const exactTimestamp = useExactTimestamp();

const companyName = company => company.name || t('COMPANIES.UNNAMED');
const contactsCount = company => Number(company.contactsCount || 0);
const lastActivity = company =>
  company.lastActivityAt
    ? dynamicTime(company.lastActivityAt, locale.value)
    : '';

const columns = computed(() => [
  {
    key: 'name',
    label: t('COMPANIES.SORT_BY.OPTIONS.NAME'),
    sortKey: 'name',
    value: companyName,
    priority: 'essential',
    minWidth: 12,
    name: true,
  },
  {
    key: 'domain',
    label: t('COMPANIES.SORT_BY.OPTIONS.DOMAIN'),
    sortKey: 'domain',
    priority: 'essential',
    minWidth: 12,
    maxWidth: 20,
    subtitle: true,
  },
  {
    key: 'contactsCount',
    label: t('COMPANIES.TABLE.CONTACTS'),
    sortKey: 'contacts_count',
    numeric: true,
    value: contactsCount,
    priority: 'useful',
    minWidth: 8,
    maxWidth: 10,
  },
  {
    key: 'lastActivityAt',
    label: t('COMPANIES.SORT_BY.OPTIONS.LAST_ACTIVITY_AT'),
    sortKey: 'last_activity_at',
    numeric: true,
    priority: 'useful',
    minWidth: 12,
    maxWidth: 16,
    value: lastActivity,
  },
]);
</script>

<template>
  <ListTable
    v-model:state="state"
    server-side
    fill
    :total="total"
    :unfiltered-total="unfilteredTotal"
    :per-page-options="[25]"
    :count-label="count => t('COMPANIES.COUNT', count, { n: count })"
    :search-placeholder="t('COMPANIES.SEARCH_PLACEHOLDER')"
    clickable
    :label="t('COMPANIES.HEADER')"
    :columns="columns"
    :rows="companies"
    :row-label="companyName"
    :is-loading="isLoading"
    :is-updating="isUpdating"
    @row-click="emit('showCompany', $event.id)"
  >
    <template #leading="{ row: company, size }">
      <Avatar
        :name="companyName(company)"
        :src="company.avatarUrl || null"
        :size="size"
        hide-offline-status
      />
    </template>
    <template #title="{ row: company }">{{ companyName(company) }}</template>
    <template #cell-domain="{ row: company }">
      <!-- The domain can be selected and copied without opening the company. -->
      <span
        v-if="company.domain"
        class="block w-fit max-w-full cursor-text truncate"
        @click.stop
      >
        {{ company.domain }}
      </span>
    </template>
    <template #cell-lastActivityAt="{ row: company }">
      <span
        v-if="company.lastActivityAt"
        class="block whitespace-nowrap"
        :data-tip="exactTimestamp(company.lastActivityAt)"
      >
        {{ lastActivity(company) }}
      </span>
    </template>
  </ListTable>
</template>
