<script setup>
import { ref, watch, computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import ShopifyAPI from '../../../api/integrations/shopify';
import ShopifyOrderItem from './ShopifyOrderItem.vue';

const props = defineProps({
  contactId: {
    type: [Number, String],
    required: true,
  },
});

const getContact = useMapGetter('contacts/getContact');
const contact = computed(() => getContact.value(props.contactId));

const hasSearchableInfo = computed(
  () => !!contact.value?.email || !!contact.value?.phone_number
);

const orders = ref([]);
const { run, abort, isPending: loading } = useAbortableRequest();
const error = ref(false);
const customers = ref([]);
const selectedCustomer = ref('');
const matchedCustomerId = ref('');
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
  orders.value = [];
  matchedCustomerId.value = '';
  const contactId = props.contactId;
  const response = await run(async signal => {
    try {
      const { data } = await ShopifyAPI.getOrders(contactId, {
        customerId,
        signal,
      });
      return { orders: data.orders, customerId: data.customer_id };
    } catch (requestError) {
      if (signal.aborted) throw requestError;
      return {
        error: true,
        customers: requestError.response?.data?.customers || [],
      };
    }
  });
  if (!response) return;
  orders.value = response.orders || [];
  error.value = Boolean(response.error);
  customers.value = response.customers || [];
  matchedCustomerId.value = response.customerId || '';
  if (
    customers.value.length &&
    !customers.value.some(customer => customer.id === selectedCustomer.value)
  ) {
    selectedCustomer.value = '';
  }
};

watch(
  () => [props.contactId, contact.value?.email, contact.value?.phone_number],
  () => {
    abort();
    orders.value = [];
    error.value = false;
    customers.value = [];
    selectedCustomer.value = '';
    matchedCustomerId.value = '';
    if (hasSearchableInfo.value) {
      fetchOrders();
    }
  },
  { immediate: true }
);
</script>

<template>
  <div class="px-4 py-2 text-n-slate-12">
    <div v-if="!hasSearchableInfo" class="text-center text-n-slate-12">
      {{ $t('CONVERSATION_SIDEBAR.SHOPIFY.MISSING_CONTACT_INFO') }}
    </div>
    <div
      v-else-if="loading"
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
