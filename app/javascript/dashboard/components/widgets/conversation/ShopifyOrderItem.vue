<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useLocale } from 'shared/composables/useLocale';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  order: {
    type: Object,
    required: true,
  },
});

const { tm } = useI18n();
const { resolvedLocale } = useLocale();
const INITIAL_ITEM_COUNT = 3;
const expanded = ref(false);
const failedImages = ref(new Set());
const lineItems = computed(() => props.order.line_items || []);
const visibleItems = computed(() =>
  expanded.value
    ? lineItems.value
    : lineItems.value.slice(0, INITIAL_ITEM_COUNT)
);
watch(
  () => props.order.id,
  () => {
    expanded.value = false;
    failedImages.value = new Set();
  }
);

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

const fulfillmentStatus = computed(() => {
  const { fulfillment_status: status } = props.order;
  if (!status) {
    return '';
  }
  const labelStatus = status === 'partial' ? 'partially_fulfilled' : status;
  return tm('CONVERSATION_SIDEBAR.SHOPIFY.FULFILLMENT_STATUS')[
    labelStatus.toUpperCase()
  ];
});

const financialStatus = computed(() => {
  const { financial_status: status } = props.order;
  if (!status) {
    return '';
  }
  return tm('CONVERSATION_SIDEBAR.SHOPIFY.FINANCIAL_STATUS')[
    status.toUpperCase()
  ];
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
    <div class="flex min-w-0 justify-between items-center gap-2">
      <div class="font-medium flex min-w-0">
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
        v-tooltip.top="financialStatus"
        :class="getStatusClass(order.financial_status)"
        class="text-xs px-2 py-1 rounded capitalize truncate"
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
        v-tooltip.top="fulfillmentStatus"
        :class="getFulfillmentClass(order.fulfillment_status)"
        class="capitalize font-medium"
      >
        {{ fulfillmentStatus }}
      </span>
    </div>
    <ul
      v-if="lineItems.length"
      class="m-0 flex list-none flex-col gap-3 py-3 ps-0"
    >
      <li
        v-for="item in visibleItems"
        :key="item.id"
        class="flex min-w-0 gap-3"
      >
        <img
          v-if="item.image_url && !failedImages.has(item.id)"
          :src="item.image_url"
          alt=""
          width="48"
          height="48"
          loading="lazy"
          referrerpolicy="no-referrer"
          class="h-12 w-12 shrink-0 rounded object-cover"
          @error="failedImages.add(item.id)"
        />
        <div class="min-w-0 flex-1 text-sm">
          <p class="m-0 break-words font-medium">{{ item.title }}</p>
          <p
            v-if="item.variant_title && item.variant_title !== 'Default Title'"
            class="m-0 break-words text-n-slate-11"
          >
            {{ item.variant_title }}
          </p>
          <p class="m-0 break-words text-n-slate-11">
            {{
              $t('CONVERSATION_SIDEBAR.SHOPIFY.ITEM_QUANTITY', {
                count: item.quantity,
              })
            }}
          </p>
          <p class="m-0 break-words text-n-slate-11">
            {{
              $t('CONVERSATION_SIDEBAR.SHOPIFY.ITEM_UNIT_PRICE', {
                price: formatCurrency(item.unit_price, item.currency),
              })
            }}
          </p>
        </div>
      </li>
    </ul>
    <p v-else class="my-2 text-sm text-n-slate-11" role="status">
      {{ $t('CONVERSATION_SIDEBAR.SHOPIFY.NO_LINE_ITEMS') }}
    </p>
    <Button
      v-if="lineItems.length > INITIAL_ITEM_COUNT"
      intent="tertiary"
      class="min-h-11 self-start"
      :aria-expanded="expanded"
      :label="
        expanded
          ? $t('CONVERSATION_SIDEBAR.SHOPIFY.SHOW_FEWER_ITEMS')
          : $t('CONVERSATION_SIDEBAR.SHOPIFY.SHOW_MORE_ITEMS', {
              count: lineItems.length - INITIAL_ITEM_COUNT,
            })
      "
      @click="expanded = !expanded"
    />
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
