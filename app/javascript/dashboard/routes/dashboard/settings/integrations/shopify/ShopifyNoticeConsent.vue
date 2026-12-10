<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';
import ShopifyCustomerPicker from './ShopifyCustomerPicker.vue';

const { t } = useI18n();
const customer = ref(null);
const source = ref('');
const occurredAt = ref('');
const granted = ref(false);
const saving = ref(false);
const result = ref('');
const selectCustomer = selection => {
  customer.value = selection;
  granted.value = false;
  source.value = '';
  occurredAt.value = '';
  result.value = '';
};
const save = async () => {
  saving.value = true;
  result.value = '';
  try {
    const consent = {
      contact_id: customer.value.contactId,
      customer_id: customer.value.customerId,
      granted: granted.value,
    };
    if (granted.value) {
      Object.assign(consent, {
        source: source.value,
        occurred_at: new Date(occurredAt.value).toISOString(),
        purpose: 'order_notifications',
      });
    }
    await ShopifyNoticesAPI.consent(consent);
    result.value = 'CONSENT_SAVED';
  } catch {
    result.value = 'CONSENT_ERROR';
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <section
    class="min-w-0 rounded-xl bg-n-card p-4 outline outline-1 outline-n-container md:p-6"
  >
    <h2 class="text-heading-3">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONSENT_TITLE') }}
    </h2>
    <form
      class="mt-1 flex min-w-0 max-w-lg flex-col gap-4"
      @submit.prevent="save"
    >
      <p class="text-sm text-n-slate-11">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONSENT_HELP') }}
      </p>
      <ShopifyCustomerPicker :disabled="saving" @select="selectCustomer" />
      <label class="flex min-h-11 cursor-pointer items-center gap-3 text-sm">
        <Checkbox
          v-model="granted"
          :disabled="saving || !customer"
          class="shrink-0"
        />
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONSENT_GRANTED') }}
      </label>
      <template v-if="granted">
        <Input
          v-model="source"
          required
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONSENT_SOURCE')"
        />
        <Input
          v-model="occurredAt"
          type="datetime-local"
          required
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONSENT_DATE')"
        />
      </template>
      <p v-if="result" role="status" class="text-sm">
        {{ t(`INTEGRATION_SETTINGS.SHOPIFY.NOTICES.${result}`) }}
      </p>
      <Button
        type="submit"
        intent="secondary"
        class="min-h-11 self-start"
        :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.SAVE_CONSENT')"
        :disabled="saving || !customer"
        :is-loading="saving"
      />
    </form>
  </section>
</template>
