<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';

import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import DeliveryStatusBadge from './DeliveryStatusBadge.vue';

const props = defineProps({
  deliveries: {
    type: Array,
    default: () => [],
  },
  loading: {
    type: Boolean,
    default: false,
  },
  noDataMessage: {
    type: String,
    default: '',
  },
});

const { t } = useI18n();
const route = useRoute();

const rows = computed(() =>
  props.deliveries.map(delivery => ({ ...delivery, id: delivery.contact.id }))
);

const columns = computed(() => [
  {
    key: 'contact',
    label: t('CAMPAIGN.WHATSAPP.ANALYTICS.TABLE.CONTACT'),
    class: 'w-[40%]',
  },
  {
    key: 'status',
    label: t('CAMPAIGN.WHATSAPP.ANALYTICS.TABLE.STATUS'),
    class: 'w-[20%]',
  },
  { key: 'reason', label: t('CAMPAIGN.WHATSAPP.ANALYTICS.TABLE.REASON') },
]);

const errorReason = delivery =>
  delivery.error_message || delivery.error_title || delivery.error_code || '';

const errorCode = delivery =>
  delivery.error_code &&
  String(delivery.error_code) !== String(errorReason(delivery))
    ? delivery.error_code
    : '';

const contactDetailsRoute = contactId => ({
  name: 'contacts_edit',
  params: {
    accountId: route.params.accountId,
    contactId,
  },
});
</script>

<template>
  <section class="flex min-w-0 flex-col gap-3">
    <h2 class="text-heading-2 text-n-slate-12">
      {{ t('CAMPAIGN.WHATSAPP.ANALYTICS.TABLE.TITLE') }}
    </h2>
    <slot name="filters" />
    <CompactTable
      :columns="columns"
      :rows="rows"
      row-key="id"
      :label="t('CAMPAIGN.WHATSAPP.ANALYTICS.TABLE.TITLE')"
      :is-loading="loading"
      :empty-message="noDataMessage"
    >
      <template #title="{ row }">
        <RouterLink
          :to="contactDetailsRoute(row.contact.id)"
          target="_blank"
          rel="noopener noreferrer"
          class="ui-link"
          @click.stop
        >
          {{ row.contact.name || '-' }}
        </RouterLink>
      </template>
      <template #title-note="{ row }">
        <span class="truncate tabular-nums text-n-slate-11">{{
          row.contact.phone_number
        }}</span>
      </template>
      <template #cell-status="{ row }">
        <DeliveryStatusBadge :status="row.status" />
      </template>
      <template #cell-reason="{ row }">
        <span v-if="errorReason(row)" class="block truncate">
          {{ errorReason(row) }}
          <span v-if="errorCode(row)" class="tabular-nums">{{
            t('CAMPAIGN.WHATSAPP.ANALYTICS.TABLE.ERROR_CODE', {
              code: errorCode(row),
            })
          }}</span>
        </span>
        <span v-else class="text-n-slate-10">-</span>
      </template>
      <template #meta="{ row }">
        <span class="block">{{ row.contact.phone_number }}</span>
        <span
          v-if="errorReason(row)"
          class="block whitespace-normal break-words"
        >
          {{ errorReason(row) }}
        </span>
        <span v-if="errorCode(row)" class="block tabular-nums">
          {{
            t('CAMPAIGN.WHATSAPP.ANALYTICS.TABLE.ERROR_CODE', {
              code: errorCode(row),
            })
          }}
        </span>
      </template>
      <template #trailing="{ row }">
        <DeliveryStatusBadge :status="row.status" />
      </template>
    </CompactTable>
    <slot name="footer" />
  </section>
</template>
