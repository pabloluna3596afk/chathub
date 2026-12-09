<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';

const { t } = useI18n();
const contactId = ref('');
const customerId = ref('');
const source = ref('');
const occurredAt = ref('');
const granted = ref(false);
const saving = ref(false);
const result = ref('');
const save = async () => {
  saving.value = true;
  result.value = '';
  try {
    const consent = {
      contact_id: Number(contactId.value),
      customer_id: customerId.value,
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
  <details class="min-w-0 border-t border-n-weak pt-3">
    <summary class="min-h-11 cursor-pointer py-3 text-base font-semibold">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONSENT_TITLE') }}
    </summary>
    <form class="flex min-w-0 flex-col gap-3 py-3" @submit.prevent="save">
      <p class="text-sm text-n-slate-11">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONSENT_HELP') }}
      </p>
      <div class="grid grid-cols-1 gap-3 md:grid-cols-2">
        <Input
          v-model="contactId"
          type="number"
          min="1"
          required
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONTACT_ID')"
        />
        <Input
          v-model="customerId"
          required
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CUSTOMER_ID')"
        />
      </div>
      <label class="flex min-h-11 cursor-pointer items-center gap-3 text-sm">
        <input
          v-model="granted"
          type="checkbox"
          class="h-4 w-4 accent-n-brand"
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
        :disabled="saving"
        :is-loading="saving"
      />
    </form>
  </details>
</template>
