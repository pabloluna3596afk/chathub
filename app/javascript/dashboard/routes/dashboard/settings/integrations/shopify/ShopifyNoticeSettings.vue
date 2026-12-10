<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';

const props = defineProps({
  config: { type: Object, required: true },
  inboxes: { type: Array, required: true },
});
const emit = defineEmits(['saved']);
const { t } = useI18n();
const form = ref(JSON.parse(JSON.stringify(props.config)));
form.value.inbox_id ||= '';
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
const inboxOptions = computed(() =>
  props.inboxes.map(inbox => ({ value: inbox.id, label: inbox.name }))
);
const fieldOptions = computed(() =>
  fields.map(value => ({
    value,
    label: t(`INTEGRATION_SETTINGS.SHOPIFY.NOTICES.FIELDS.${value}`),
  }))
);
const selection = event => form.value.events[event];
const templateFor = event =>
  templates.value.find(
    item =>
      item.name === selection(event)?.name &&
      item.language === selection(event)?.language
  );
const templateKey = template => `${template.name}:${template.language}`;
const templateOptions = computed(() => [
  { value: '', label: t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.OFF') },
  ...templates.value.map(template => ({
    value: templateKey(template),
    label: t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.TEMPLATE_OPTION', template),
  })),
]);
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
    <div class="flex min-h-11 items-center gap-3 text-sm">
      <Switch
        v-model="form.enabled"
        :aria-label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.ENABLE')"
      />
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.ENABLE') }}
    </div>
    <ComboBox
      id="shopify-notice-inbox"
      v-model="form.inbox_id"
      :options="inboxOptions"
      :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.INBOX')"
      :placeholder="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.SELECT_INBOX')"
      :allow-deselect="false"
      teleport
      @update:model-value="resetEvents"
    />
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
      <ComboBox
        :id="`shopify-template-${event}`"
        :model-value="selectedKey(event)"
        :options="templateOptions"
        :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.TEMPLATE')"
        :placeholder="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.OFF')"
        :allow-deselect="false"
        teleport
        @update:model-value="choose(event, $event)"
      />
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
          <ComboBox
            :id="`shopify-field-${event}-${key}`"
            v-model="selection(event).body[key]"
            :options="fieldOptions"
            :label="
              t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.PARAMETER', { key })
            "
            :allow-deselect="false"
            teleport
          />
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
