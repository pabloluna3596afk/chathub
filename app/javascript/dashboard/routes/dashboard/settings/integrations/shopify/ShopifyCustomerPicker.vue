<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ContactAPI from 'dashboard/api/contacts';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';

defineProps({ disabled: { type: Boolean, default: false } });
const emit = defineEmits(['select']);
const { t } = useI18n();
const contactId = ref('');
const selectedContact = ref(null);
const contacts = ref([]);
const customerId = ref('');
const customers = ref([]);
const requiresSelection = ref(false);
const searchError = ref(false);
const lookupError = ref(false);
const lookedUp = ref(false);
const searchQuery = ref('');
const {
  run: search,
  abort: cancelSearch,
  isPending: searching,
} = useAbortableRequest();
const {
  run: lookup,
  abort: cancelLookup,
  isPending: resolving,
} = useAbortableRequest();
const contactLabel = contact =>
  [contact.name, contact.email || contact.phone_number]
    .filter(Boolean)
    .join(' · ');
const contactOptions = computed(() =>
  contacts.value.map(contact => ({
    value: contact.id,
    label: contactLabel(contact),
  }))
);
const customerOptions = computed(() =>
  customers.value.map(customer => ({
    value: customer.id,
    label: [customer.displayName, customer.email, customer.phone]
      .filter(Boolean)
      .join(' · '),
  }))
);
const selectedCustomer = computed(() =>
  customers.value.find(customer => customer.id === customerId.value)
);
const publish = () =>
  emit(
    'select',
    selectedCustomer.value
      ? { contactId: contactId.value, customerId: customerId.value }
      : null
  );

const fetchContacts = useDebounceFn(async query => {
  if (!query) return;
  try {
    const response = await search(signal =>
      ContactAPI.search(query, 1, 'name', '', { signal })
    );
    if (response) contacts.value = response.data.payload;
  } catch {
    searchError.value = true;
  }
}, 300);
const searchContacts = query => {
  cancelSearch();
  searchQuery.value = query.trim();
  contacts.value = [];
  searchError.value = false;
  fetchContacts(searchQuery.value);
};
const resolveCustomer = async () => {
  cancelLookup();
  customerId.value = '';
  customers.value = [];
  lookedUp.value = false;
  lookupError.value = false;
  publish();
  if (!contactId.value) return;
  try {
    const response = await lookup(signal =>
      ShopifyNoticesAPI.customers(contactId.value, { signal })
    );
    if (!response) return;
    customers.value = response.data.customers;
    requiresSelection.value = response.data.requires_selection;
    lookedUp.value = true;
    if (customers.value.length === 1 && !requiresSelection.value) {
      customerId.value = customers.value[0].id;
      publish();
    }
  } catch {
    lookupError.value = true;
  }
};
const selectContact = id => {
  selectedContact.value =
    contacts.value.find(contact => contact.id === id) || null;
  resolveCustomer();
};
</script>

<template>
  <div class="flex min-w-0 flex-col gap-3">
    <ComboBox
      v-model="contactId"
      :label="t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.CONTACT')"
      :options="contactOptions"
      :display-label="selectedContact ? contactLabel(selectedContact) : ''"
      :placeholder="t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.SEARCH')"
      :search-placeholder="t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.SEARCH')"
      :empty-state="
        t(
          searchQuery
            ? 'INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.NO_CONTACTS'
            : 'INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.SEARCH'
        )
      "
      :loading="searching"
      :search-error="searchError"
      :disabled="disabled"
      use-api-results
      teleport
      @search="searchContacts"
      @update:model-value="selectContact"
    />
    <p v-if="resolving" role="status" class="text-sm text-n-slate-11">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.RESOLVING') }}
    </p>
    <div
      v-else-if="lookupError"
      role="alert"
      class="flex flex-col items-start gap-2"
    >
      <p class="text-sm text-n-ruby-11">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.ERROR') }}
      </p>
      <Button
        intent="secondary"
        :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.RETRY')"
        @click="resolveCustomer"
      />
    </div>
    <template v-else-if="lookedUp">
      <p v-if="!customers.length" role="status" class="text-sm text-n-slate-11">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.NO_MATCH') }}
      </p>
      <template v-else-if="requiresSelection">
        <ComboBox
          v-model="customerId"
          :options="customerOptions"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.CHOOSE')"
          :help="t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.AMBIGUOUS')"
          :placeholder="t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.CHOOSE')"
          :allow-deselect="false"
          :disabled="disabled"
          teleport
          @update:model-value="publish"
        />
      </template>
      <p
        v-else-if="selectedCustomer"
        role="status"
        class="break-words text-sm text-n-slate-11"
      >
        {{
          t('INTEGRATION_SETTINGS.SHOPIFY.CUSTOMER.MATCHED', {
            name:
              selectedCustomer.displayName ||
              selectedCustomer.email ||
              selectedCustomer.phone,
          })
        }}
      </p>
    </template>
  </div>
</template>
