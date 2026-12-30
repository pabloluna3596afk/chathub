<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { usePageSaveSection } from 'dashboard/composables/usePageSave';

const props = defineProps({
  config: { type: Object, required: true },
  inboxes: { type: Array, required: true },
});
const emit = defineEmits(['saved']);
const { t } = useI18n();
const form = ref(JSON.parse(JSON.stringify(props.config)));
form.value.inbox_id ||= '';
const baseline = ref(JSON.stringify(form.value));
const dirty = computed(() => JSON.stringify(form.value) !== baseline.value);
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
  if (form.value.enabled && !props.inboxes.length) return false;
  saving.value = true;
  result.value = '';
  const submitted = JSON.parse(JSON.stringify(form.value));
  try {
    const { data } = await ShopifyNoticesAPI.save(
      disable || (!submitted.enabled && !submitted.inbox_id)
        ? { enabled: false }
        : submitted
    );
    if (disable || form.value.enabled === submitted.enabled)
      form.value.enabled = data.enabled;
    baseline.value = JSON.stringify(
      disable
        ? { ...JSON.parse(baseline.value), enabled: data.enabled }
        : { ...submitted, enabled: data.enabled }
    );
    emit('saved', data);
    result.value = 'SAVED';
    return true;
  } catch {
    result.value = 'SAVE_ERROR';
    return false;
  } finally {
    saving.value = false;
  }
};
const discard = () => {
  form.value = JSON.parse(baseline.value);
  result.value = '';
};
const saveSection = () => save();
const managed = usePageSaveSection({
  hasChanges: dirty,
  save: saveSection,
  discard,
  label: () => t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.TITLE'),
});
</script>

<template>
  <form
    class="flex min-w-0 flex-col gap-4 rounded-xl bg-n-card p-4 outline outline-1 outline-n-container md:p-6"
    @submit.prevent="saveSection"
  >
    <div class="max-w-2xl">
      <h2 class="text-heading-3">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.TITLE') }}
      </h2>
      <p class="mt-1 text-body-main text-n-slate-11">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.HELP') }}
      </p>
    </div>
    <div class="flex min-h-11 items-center gap-3 text-body-main">
      <Checkbox
        v-model="form.enabled"
        :aria-label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.ENABLE')"
      />
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.ENABLE') }}
    </div>
    <div class="flex min-w-0 max-w-lg flex-col gap-2">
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
      <p
        v-else-if="form.inbox_id && !templates.length"
        role="status"
        class="text-body-main text-n-slate-11"
      >
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.NO_TEMPLATES') }}
      </p>
    </div>
    <div class="grid min-w-0 grid-cols-1 items-start gap-4 xl:grid-cols-2">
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
    </div>
    <p class="text-sm text-n-slate-11">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.PAID_HELP') }}
    </p>
    <p v-if="result" role="status" class="text-sm">
      {{ t(`INTEGRATION_SETTINGS.SHOPIFY.NOTICES.${result}`) }}
    </p>
    <div class="flex flex-wrap items-center gap-3">
      <Button
        v-if="config.enabled"
        type="button"
        intent="secondary"
        class="min-h-11 self-start"
        :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.PAUSE')"
        :disabled="saving"
        @click="save(true)"
      />
    </div>
    <SaveBar
      v-if="!managed"
      :has-changes="dirty"
      :saving="saving"
      :error="
        result === 'SAVE_ERROR'
          ? t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.SAVE_ERROR')
          : ''
      "
      @save="saveSection"
      @discard="discard"
    />
  </form>
</template>
