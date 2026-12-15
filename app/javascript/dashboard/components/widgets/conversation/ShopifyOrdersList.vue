<script setup>
import { ref, watch, computed } from 'vue';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import { contactIdentity } from 'dashboard/store/modules/shopifyOrders';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import ShopifyOrderItem from './ShopifyOrderItem.vue';

const props = defineProps({
  conversationId: {
    type: [Number, String],
    required: true,
  },
  contactId: {
    type: [Number, String],
    required: true,
  },
});

const getContact = useMapGetter('contacts/getContact');
const store = useStore();
const accountId = useMapGetter('getCurrentAccountId');
const userId = useMapGetter('getCurrentUserID');
const getIntegration = useMapGetter('integrations/getIntegration');
const isFeatureEnabled = useMapGetter('accounts/isFeatureEnabledonAccount');
const enabled = computed(() =>
  isFeatureEnabled.value(accountId.value, FEATURE_FLAGS.SHOPIFY)
);
const contact = computed(() => getContact.value(props.contactId));
const hook = computed(() => getIntegration.value('shopify').hooks?.[0]);
const context = computed(() => ({
  accountId: accountId.value,
  contactId: props.contactId,
  conversationId: props.conversationId,
  shop: `${hook.value?.id}:${hook.value?.reference_id}`,
  identity: contactIdentity(contact.value),
}));
const cachedOrders = computed(() =>
  store.getters['shopifyOrders/getOrders'](context.value)
);

const hasSearchableInfo = computed(
  () => !!contact.value?.email || !!contact.value?.phone_number
);
const canFetchOrders = computed(
  () => hasSearchableInfo.value && hook.value && userId.value && enabled.value
);

const orders = computed(() => cachedOrders.value?.orders || []);
const { run, abort, isPending: loading } = useAbortableRequest();
const error = ref(false);
const refreshError = ref(false);
const customers = ref([]);
const selectedCustomer = ref('');
const matchedCustomerId = computed(() => cachedOrders.value?.customerId || '');
const customerOptions = computed(() =>
  customers.value.map(customer => ({
    value: customer.id,
    label: [customer.displayName, customer.email, customer.phone]
      .filter(Boolean)
      .join(' · '),
  }))
);

const fetchOrders = async (customerId = undefined) => {
  error.value = false;
  refreshError.value = false;
  const response = await run(signal =>
    store.dispatch('shopifyOrders/get', {
      context: context.value,
      customerId,
      signal,
    })
  );
  if (!response) return;
  error.value = Boolean(response.error) && !cachedOrders.value;
  refreshError.value = Boolean(response.error) && !!cachedOrders.value;
  customers.value = response.customers || [];
  if (
    customers.value.length &&
    !customers.value.some(customer => customer.id === selectedCustomer.value)
  ) {
    selectedCustomer.value = '';
  }
};

watch(
  () => [context.value, userId.value, hook.value?.status, enabled.value],
  () => {
    abort();
    error.value = false;
    refreshError.value = false;
    customers.value = [];
    selectedCustomer.value = '';
    if (canFetchOrders.value) {
      fetchOrders();
    }
  },
  { immediate: true }
);

watch(cachedOrders, (entry, previous) => {
  if (!entry && previous && canFetchOrders.value && !loading.value) {
    fetchOrders();
  }
});
</script>

<template>
  <div class="px-4 py-2 text-n-slate-12">
    <p v-if="refreshError" role="status" class="mb-2 text-sm text-n-slate-11">
      {{ $t('CONVERSATION_SIDEBAR.SHOPIFY.REFRESH_ERROR') }}
    </p>
    <div v-if="!hasSearchableInfo" class="text-center text-n-slate-12">
      {{ $t('CONVERSATION_SIDEBAR.SHOPIFY.MISSING_CONTACT_INFO') }}
    </div>
    <div
      v-else-if="loading && !cachedOrders"
      role="status"
      class="flex justify-center items-center p-4"
    >
      <Spinner :size="32" class="text-n-brand" />
      <span class="sr-only">{{
        $t('CONVERSATION_SIDEBAR.SHOPIFY.LOADING')
      }}</span>
    </div>
    <div v-else-if="customers.length" class="flex min-w-0 flex-col gap-3">
      <ComboBox
        :id="`shopify-customer-${contactId}`"
        v-model="selectedCustomer"
        :options="customerOptions"
        :label="$t('CONVERSATION_SIDEBAR.SHOPIFY.SELECT_CUSTOMER')"
        :placeholder="$t('CONVERSATION_SIDEBAR.SHOPIFY.CHOOSE_CUSTOMER')"
        :allow-deselect="false"
      />
      <Button
        intent="secondary"
        :label="$t('CONVERSATION_SIDEBAR.SHOPIFY.LOAD_SELECTED')"
        :disabled="!selectedCustomer"
        @click="fetchOrders(selectedCustomer)"
      />
    </div>
    <div
      v-else-if="error"
      role="alert"
      class="flex flex-col items-center gap-2 text-center text-n-ruby-12"
    >
      {{ $t('CONVERSATION_SIDEBAR.SHOPIFY.ERROR') }}
      <Button
        intent="secondary"
        :label="$t('CONVERSATION_SIDEBAR.SHOPIFY.RETRY')"
        @click="fetchOrders(selectedCustomer || undefined)"
      />
    </div>
    <div
      v-else-if="!orders.length"
      role="status"
      class="text-center text-n-slate-12"
    >
      {{
        matchedCustomerId
          ? $t('CONVERSATION_SIDEBAR.SHOPIFY.NO_CUSTOMER_ORDERS')
          : $t('CONVERSATION_SIDEBAR.SHOPIFY.NO_SHOPIFY_ORDERS')
      }}
    </div>
    <div v-else>
      <ShopifyOrderItem
        v-for="order in orders"
        :key="order.id"
        :order="order"
      />
    </div>
  </div>
</template>
