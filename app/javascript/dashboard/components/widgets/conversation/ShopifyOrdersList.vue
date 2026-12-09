<script setup>
import { ref, watch, computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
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
const customerIds = ref([]);
const selectedCustomer = ref('');

const fetchOrders = async (customerId = undefined) => {
  error.value = false;
  orders.value = [];
  const contactId = props.contactId;
  const response = await run(async signal => {
    try {
      const { data } = await ShopifyAPI.getOrders(contactId, {
        customerId,
        signal,
      });
      return { orders: data.orders };
    } catch (requestError) {
      if (signal.aborted) throw requestError;
      return {
        error: true,
        customerIds: requestError.response?.data?.customer_ids || [],
      };
    }
  });
  if (!response) return;
  orders.value = response.orders || [];
  error.value = Boolean(response.error);
  customerIds.value = response.customerIds || [];
};

watch(
  () => [props.contactId, contact.value?.email, contact.value?.phone_number],
  () => {
    abort();
    orders.value = [];
    error.value = false;
    customerIds.value = [];
    selectedCustomer.value = '';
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
      {{ $t('CONVERSATION_SIDEBAR.SHOPIFY.NO_SHOPIFY_ORDERS') }}
    </div>
    <div v-else-if="loading" class="flex justify-center items-center p-4">
      <Spinner size="32" class="text-n-brand" />
    </div>
    <div v-else-if="customerIds.length" class="flex min-w-0 flex-col gap-3">
      <label :for="`shopify-customer-${contactId}`" class="text-sm">{{
        $t('CONVERSATION_SIDEBAR.SHOPIFY.SELECT_CUSTOMER')
      }}</label>
      <select
        :id="`shopify-customer-${contactId}`"
        v-model="selectedCustomer"
        class="min-h-11 w-full rounded-md border border-n-weak bg-n-solid-1 px-2 text-sm"
      >
        <option value="" disabled>
          {{ $t('CONVERSATION_SIDEBAR.SHOPIFY.CHOOSE_CUSTOMER') }}
        </option>
        <option v-for="id in customerIds" :key="id" :value="id">
          {{ id }}
        </option>
      </select>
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
        @click="fetchOrders()"
      />
    </div>
    <div v-else-if="!orders.length" class="text-center text-n-slate-12">
      {{ $t('CONVERSATION_SIDEBAR.SHOPIFY.NO_SHOPIFY_ORDERS') }}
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
