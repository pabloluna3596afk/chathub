<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';

const props = defineProps({
  config: { type: Object, required: true },
  inboxes: { type: Array, required: true },
});
const emit = defineEmits(['saved']);
const { t } = useI18n();
const form = ref(JSON.parse(JSON.stringify(props.config)));
const saving = ref(false);
const result = ref('');
const events = ['order_created', 'fulfillment_updated'];
const fields = [
  'name',
  'order_number',
  'tracking_number',
  'tracking_url',
  'tracking_company',
  'status',
  'shipment_status',
];
const templates = computed(
  () =>
    props.inboxes.find(item => item.id === form.value.inbox_id)?.templates || []
);
const selection = event => form.value.events[event];
const templateFor = event =>
  templates.value.find(
    item =>
      item.name === selection(event)?.name &&
      item.language === selection(event)?.language
  );
const templateKey = template => `${template.name}:${template.language}`;
const selectedKey = event =>
  selection(event) ? templateKey(selection(event)) : '';
const bodyText = event =>
  templateFor(event)?.components.find(item => item.type === 'BODY')?.text || '';
const choose = (event, key) => {
  if (!key) {
    delete form.value.events[event];
    return;
  }
  const template = templates.value.find(item => templateKey(item) === key);
  const body =
    template.components.find(item => item.type === 'BODY')?.text || '';
  const parameters = [...body.matchAll(/\{\{(\w+)\}\}/g)].map(
    match => match[1]
  );
  form.value.events[event] = {
    name: template.name,
    language: template.language,
    body: Object.fromEntries(parameters.map(keyName => [keyName, 'name'])),
  };
};
const resetEvents = () => {
  form.value.events = {};
};
const save = async (disable = false) => {
  saving.value = true;
  result.value = '';
  try {
    const { data } = await ShopifyNoticesAPI.save(
      disable || (!form.value.enabled && !form.value.inbox_id)
        ? { enabled: false }
        : form.value
    );
    form.value.enabled = data.enabled;
    emit('saved', data);
    result.value = 'SAVED';
  } catch {
    result.value = 'SAVE_ERROR';
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <form class="flex min-w-0 flex-col gap-4" @submit.prevent="save()">
    <div>
      <h2 class="text-base font-semibold">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.TITLE') }}
      </h2>
      <p class="mt-1 text-sm text-n-slate-11">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.HELP') }}
      </p>
    </div>
    <label class="flex min-h-11 cursor-pointer items-center gap-3 text-sm">
      <input
        v-model="form.enabled"
        type="checkbox"
        class="h-4 w-4 accent-n-brand"
      />
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.ENABLE') }}
    </label>
    <label for="shopify-notice-inbox" class="text-sm font-medium">{{
      t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.INBOX')
    }}</label>
    <select
      id="shopify-notice-inbox"
      v-model="form.inbox_id"
      class="min-h-11 w-full rounded-lg border border-n-weak bg-n-solid-1 px-3 text-sm"
      :required="form.enabled"
      @change="resetEvents"
    >
      <option :value="null" disabled>
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.SELECT_INBOX') }}
      </option>
      <option v-for="inbox in inboxes" :key="inbox.id" :value="inbox.id">
        {{ inbox.name }}
      </option>
    </select>
    <p v-if="!inboxes.length" class="text-sm text-n-slate-11">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.NO_INBOX') }}
    </p>
    <fieldset
      v-for="event in events"
      :key="event"
      class="flex min-w-0 flex-col gap-3 rounded-lg border border-n-weak p-4"
    >
      <legend class="px-1 text-sm font-semibold">
        {{ t(`INTEGRATION_SETTINGS.SHOPIFY.NOTICES.EVENTS.${event}`) }}
      </legend>
      <label :for="`shopify-template-${event}`" class="text-sm">{{
        t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.TEMPLATE')
      }}</label>
      <select
        :id="`shopify-template-${event}`"
        :value="selectedKey(event)"
        class="min-h-11 w-full rounded-lg border border-n-weak bg-n-solid-1 px-3 text-sm"
        @change="choose(event, $event.target.value)"
      >
        <option value="">
          {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.OFF') }}
        </option>
        <option
          v-for="template in templates"
          :key="templateKey(template)"
          :value="templateKey(template)"
        >
          {{ template.name }} ({{ template.language }})
        </option>
      </select>
      <template v-if="selection(event)">
        <p
          class="whitespace-pre-wrap break-words rounded-md bg-n-alpha-2 p-3 text-sm"
        >
          {{ bodyText(event) }}
        </p>
        <div
          v-for="(_, key) in selection(event).body"
          :key="key"
          class="flex flex-col gap-2"
        >
          <label :for="`shopify-field-${event}-${key}`" class="text-sm">{{
            t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.PARAMETER', { key })
          }}</label>
          <select
            :id="`shopify-field-${event}-${key}`"
            v-model="selection(event).body[key]"
            class="min-h-11 w-full rounded-lg border border-n-weak bg-n-solid-1 px-3 text-sm"
          >
            <option v-for="field in fields" :key="field" :value="field">
              {{ t(`INTEGRATION_SETTINGS.SHOPIFY.NOTICES.FIELDS.${field}`) }}
            </option>
          </select>
        </div>
      </template>
    </fieldset>
    <p class="text-sm text-n-slate-11">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.PAID_HELP') }}
    </p>
    <p v-if="result" role="status" class="text-sm">
      {{ t(`INTEGRATION_SETTINGS.SHOPIFY.NOTICES.${result}`) }}
    </p>
    <Button
      v-if="config.enabled"
      type="button"
      intent="secondary"
      class="min-h-11 self-start"
      :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.PAUSE')"
      :disabled="saving"
      @click="save(true)"
    />
    <Button
      type="submit"
      intent="primary"
      class="min-h-11 self-start"
      :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.SAVE')"
      :disabled="saving || (form.enabled && !inboxes.length)"
      :is-loading="saving"
    />
  </form>
</template>
