<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { useExactTimestamp } from 'shared/composables/useExactTimestamp';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

defineProps({
  companies: { type: Array, default: () => [] },
  activeSort: { type: String, default: 'name' },
  activeOrdering: { type: String, default: '' },
  isLoading: { type: Boolean, default: false },
  isUpdating: { type: Boolean, default: false },
});
const emit = defineEmits(['showCompany', 'update:sort']);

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
    class: 'w-2/5',
  },
  {
    key: 'domain',
    label: t('COMPANIES.SORT_BY.OPTIONS.DOMAIN'),
    sortKey: 'domain',
  },
  {
    key: 'contactsCount',
    label: t('COMPANIES.TABLE.CONTACTS'),
    sortKey: 'contacts_count',
    numeric: true,
    value: contactsCount,
    class: 'w-[7.5rem]',
  },
  {
    key: 'lastActivityAt',
    label: t('COMPANIES.SORT_BY.OPTIONS.LAST_ACTIVITY_AT'),
    sortKey: 'last_activity_at',
    numeric: true,
    class: 'w-[11rem]',
  },
]);

const summary = company =>
  [
    company.domain,
    contactsCount(company) &&
      t('COMPANIES.CONTACTS_COUNT', { n: contactsCount(company) }),
  ]
    .filter(Boolean)
    .join(' · ');
</script>

<template>
  <CompactTable
    clickable
    :label="t('COMPANIES.HEADER')"
    :columns="columns"
    :rows="companies"
    :row-label="companyName"
    :active-sort="activeSort"
    :active-ordering="activeOrdering"
    :is-loading="isLoading"
    :is-updating="isUpdating"
    @row-click="emit('showCompany', $event.id)"
    @update:sort="emit('update:sort', $event)"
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
        class="inline-block max-w-full cursor-text truncate align-middle"
        @click.stop
      >
        {{ company.domain }}
      </span>
    </template>
    <template #cell-lastActivityAt="{ row: company }">
      <span
        v-if="company.lastActivityAt"
        class="block truncate"
        :data-tip="exactTimestamp(company.lastActivityAt)"
      >
        {{ lastActivity(company) }}
      </span>
    </template>
    <template #meta="{ row: company }">{{ summary(company) }}</template>
    <template #trailing="{ row: company }">
      {{ lastActivity(company) }}
    </template>
  </CompactTable>
</template>
