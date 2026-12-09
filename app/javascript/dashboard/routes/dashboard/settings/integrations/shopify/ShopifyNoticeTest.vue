<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';

const props = defineProps({ config: { type: Object, required: true } });
const { t } = useI18n();
const customerId = ref('');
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

const review = async () => {
  busy.value = true;
  result.value = '';
  preview.value = null;
  try {
    request.value = {
      customer_id: customerId.value,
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
  <details class="min-w-0 border-t border-n-weak pt-3">
    <summary class="min-h-11 cursor-pointer py-3 text-base font-semibold">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.TEST.TITLE') }}
    </summary>
    <div class="flex min-w-0 flex-col gap-3 py-3">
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
          <Input
            v-model="customerId"
            required
            :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CUSTOMER_ID')"
          />
          <label for="shopify-test-event" class="text-sm font-medium">{{
            t('INTEGRATION_SETTINGS.SHOPIFY.TEST.EVENT')
          }}</label>
          <select
            id="shopify-test-event"
            v-model="event"
            class="min-h-11 w-full rounded-lg border border-n-weak bg-n-solid-1 px-3 text-sm"
          >
            <option value="order_created">
              {{
                t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.EVENTS.order_created')
              }}
            </option>
            <option value="fulfillment_updated">
              {{
                t(
                  'INTEGRATION_SETTINGS.SHOPIFY.NOTICES.EVENTS.fulfillment_updated'
                )
              }}
            </option>
          </select>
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
          :disabled="busy || attempted || !configured"
        />
      </form>
      <div
        v-if="preview"
        class="flex flex-col gap-3 rounded-lg border border-n-weak p-4"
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
  </details>
</template>
