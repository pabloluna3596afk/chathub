<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useLocale } from 'shared/composables/useLocale';

const props = defineProps({
  order: {
    type: Object,
    required: true,
  },
});

const { t } = useI18n();
const { resolvedLocale } = useLocale();

const formatDate = dateString => {
  return new Intl.DateTimeFormat(resolvedLocale.value, {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
  }).format(new Date(dateString));
};

const formatCurrency = (amount, currency) => {
  return new Intl.NumberFormat(resolvedLocale.value, {
    style: 'currency',
    currency: currency || 'USD',
  }).format(amount);
};

const getStatusClass = status => {
  const classes = {
    paid: 'bg-n-teal-5 text-n-teal-12',
  };
  return classes[status] || 'bg-n-solid-3 text-n-slate-12';
};

const getStatusI18nKey = (type, status = '') => {
  return `CONVERSATION_SIDEBAR.SHOPIFY.${type.toUpperCase()}_STATUS.${status.toUpperCase()}`;
};

const fulfillmentStatus = computed(() => {
  const { fulfillment_status: status } = props.order;
  if (!status) {
    return '';
  }
  const labelStatus = status === 'partial' ? 'partially_fulfilled' : status;
  return t(getStatusI18nKey('FULFILLMENT', labelStatus));
});

const financialStatus = computed(() => {
  const { financial_status: status } = props.order;
  if (!status) {
    return '';
  }
  return t(getStatusI18nKey('FINANCIAL', status));
});

const getFulfillmentClass = status => {
  const classes = {
    fulfilled: 'text-n-teal-9',
    partial: 'text-n-amber-9',
    unfulfilled: 'text-n-ruby-9',
  };
  return classes[status] || 'text-n-slate-11';
};

const tracking = computed(() =>
  (props.order.fulfillments || []).flatMap(
    fulfillment => fulfillment.tracking_info
  )
);
const trackingUrl = value => {
  if (!value) return null;
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && !url.username && !url.password
      ? url.href
      : null;
  } catch {
    return null;
  }
};
</script>

<template>
  <div
    class="py-3 border-b border-n-weak last:border-b-0 flex flex-col gap-1.5"
  >
    <div class="flex justify-between items-center">
      <div class="font-medium flex">
        <a
          :href="order.admin_url"
          target="_blank"
          rel="noopener noreferrer"
          class="hover:underline text-n-slate-12 cursor-pointer truncate"
        >
          {{
            order.name ||
            $t('CONVERSATION_SIDEBAR.SHOPIFY.ORDER_ID', { id: order.id })
          }}
          <i class="i-lucide-external-link pl-5" />
        </a>
      </div>
      <div
        :class="getStatusClass(order.financial_status)"
        class="text-xs px-2 py-1 rounded capitalize truncate"
        :title="financialStatus"
      >
        {{ financialStatus }}
      </div>
    </div>
    <div class="text-sm text-n-slate-12">
      <span class="text-n-slate-11 border-r border-n-weak pr-2">
        {{ formatDate(order.created_at) }}
      </span>
      <span class="text-n-slate-11 pl-2">
        {{ formatCurrency(order.total_price, order.currency) }}
      </span>
    </div>
    <div v-if="fulfillmentStatus">
      <span
        :class="getFulfillmentClass(order.fulfillment_status)"
        class="capitalize font-medium"
        :title="fulfillmentStatus"
      >
        {{ fulfillmentStatus }}
      </span>
    </div>
    <div
      v-for="(item, index) in tracking"
      :key="index"
      class="flex min-w-0 flex-col gap-1 text-sm"
    >
      <span v-if="item.company" class="text-n-slate-11">{{
        item.company
      }}</span>
      <a
        v-if="trackingUrl(item.url)"
        :href="trackingUrl(item.url)"
        target="_blank"
        rel="noopener noreferrer"
        class="min-h-11 break-words py-2 text-n-blue-text underline"
      >
        {{
          $t('CONVERSATION_SIDEBAR.SHOPIFY.TRACK_SHIPMENT', {
            number: item.number || '',
          })
        }}
      </a>
      <span v-else-if="item.number" class="break-words">{{
        $t('CONVERSATION_SIDEBAR.SHOPIFY.TRACKING_NUMBER', {
          number: item.number,
        })
      }}</span>
    </div>
  </div>
</template>
