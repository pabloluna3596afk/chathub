<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';
import ShopifyCustomerPicker from './ShopifyCustomerPicker.vue';

const props = defineProps({ config: { type: Object, required: true } });
const { t } = useI18n();
const customer = ref(null);
const event = ref('order_created');
const values = ref({});
const preview = ref(null);
const request = ref(null);
const busy = ref(false);
const attempted = ref(false);
const result = ref('');
const fields = computed(() => [
  ...new Set(Object.values(props.config.events[event.value]?.body || {})),
]);
const configured = computed(() => Boolean(props.config.events[event.value]));
const eventOptions = computed(() =>
  ['order_created', 'fulfillment_updated'].map(value => ({
    value,
    label: t(`INTEGRATION_SETTINGS.SHOPIFY.NOTICES.EVENTS.${value}`),
  }))
);
const selectCustomer = selection => {
  customer.value = selection;
  preview.value = null;
  request.value = null;
  result.value = '';
};

const review = async () => {
  busy.value = true;
  result.value = '';
  preview.value = null;
  try {
    request.value = {
      customer_id: customer.value.customerId,
      event: event.value,
      values: Object.fromEntries(
        fields.value.map(field => [field, values.value[field] || ''])
      ),
      request_id: crypto.randomUUID(),
      confirmed: false,
    };
    const { data } = await ShopifyNoticesAPI.test(request.value);
    request.value.preview_digest = data.preview_digest;
    preview.value = data;
  } catch {
    result.value = 'PREVIEW_ERROR';
  } finally {
    busy.value = false;
  }
};

const send = async () => {
  busy.value = true;
  attempted.value = true;
  result.value = '';
  try {
    await ShopifyNoticesAPI.test({ ...request.value, confirmed: true });
    result.value = 'QUEUED';
  } catch {
    result.value = 'SEND_UNKNOWN';
  } finally {
    busy.value = false;
    preview.value = null;
  }
};
</script>

<template>
  <section
    class="min-w-0 rounded-xl bg-n-card p-4 outline outline-1 outline-n-container md:p-6"
  >
    <h2 class="text-heading-3">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.TEST.TITLE') }}
    </h2>
    <div class="mt-1 flex min-w-0 max-w-lg flex-col gap-4">
      <p class="text-sm text-n-slate-11">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.TEST.HELP') }}
      </p>
      <form class="flex min-w-0 flex-col gap-3" @submit.prevent="review">
        <fieldset
          :disabled="busy || attempted"
          class="flex min-w-0 flex-col gap-3"
          @input="preview = null"
          @change="preview = null"
        >
          <ShopifyCustomerPicker
            :disabled="busy || attempted"
            @select="selectCustomer"
          />
          <ComboBox
            id="shopify-test-event"
            v-model="event"
            :label="t('INTEGRATION_SETTINGS.SHOPIFY.TEST.EVENT')"
            :options="eventOptions"
            :allow-deselect="false"
            :disabled="busy || attempted"
            teleport
            @update:model-value="preview = null"
          />
          <Input
            v-for="field in fields"
            :key="field"
            v-model="values[field]"
            required
            :label="t(`INTEGRATION_SETTINGS.SHOPIFY.NOTICES.FIELDS.${field}`)"
          />
        </fieldset>
        <p v-if="!configured" class="text-sm">
          {{ t('INTEGRATION_SETTINGS.SHOPIFY.TEST.CONFIGURE_FIRST') }}
        </p>
        <Button
          type="submit"
          intent="secondary"
          class="min-h-11 self-start"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.TEST.REVIEW')"
          :disabled="busy || attempted || !configured || !customer"
        />
      </form>
      <div
        v-if="preview"
        class="flex min-w-0 flex-col gap-3 rounded-lg bg-n-alpha-2 p-4"
      >
        <p class="break-words text-sm">
          {{
            t('INTEGRATION_SETTINGS.SHOPIFY.TEST.RECIPIENT', {
              name: preview.contact.name,
              phone: preview.contact.phone_number,
            })
          }}
        </p>
        <p class="whitespace-pre-wrap break-words text-sm">
          {{ preview.content }}
        </p>
        <Button
          intent="primary"
          class="min-h-11 self-start"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.TEST.SEND')"
          :disabled="busy || attempted"
          @click="send"
        />
      </div>
      <p v-if="result" role="status" class="text-sm">
        {{ t(`INTEGRATION_SETTINGS.SHOPIFY.TEST.${result}`) }}
      </p>
    </div>
  </section>
</template>
