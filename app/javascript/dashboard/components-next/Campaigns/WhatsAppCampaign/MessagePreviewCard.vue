<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';

import { WA_COMPONENT_TYPES as COMPONENT_TYPES } from 'dashboard/services/TemplateConstants';
import { CHAT_SKIN } from 'dashboard/helper/chatSkin';
import {
  findComponentByType,
  renderTemplatePreview,
  buildTemplateButtonsSnapshot,
  buildTemplateParameters,
} from 'dashboard/helper/templateHelper';
import WhatsappTemplateContent from 'dashboard/components-next/message/bubbles/WhatsappTemplateContent.vue';
import EditableBody from 'dashboard/components-next/whatsapp/send-center/EditableBody.vue';
import EditableTemplateButton from 'dashboard/components-next/whatsapp/send-center/EditableTemplateButton.vue';
import { templateFieldLabel } from 'dashboard/components-next/whatsapp/send-center/helpers';
import { useSystemVariables } from 'dashboard/components-next/whatsapp/send-center/useSystemVariables';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import VariablePreviewDiagnostics from 'dashboard/components-next/variable/VariablePreviewDiagnostics.vue';
import { provideMessageContext } from 'dashboard/components-next/message/provider';
import {
  MESSAGE_VARIANTS,
  ORIENTATION,
} from 'dashboard/components-next/message/constants';

const props = defineProps({
  inboxId: { type: [Number, String], default: null },
  attempted: { type: Boolean, default: false },
  contact: { type: Object, default: null },
  isLoading: { type: Boolean, default: false },
  hasError: { type: Boolean, default: false },
  hasAudience: { type: Boolean, default: false },
  template: {
    type: Object,
    default: null,
  },
  processedParams: {
    type: Object,
    default: () => ({}),
  },
  sourceTemplate: { type: Object, default: null },
  sourceParams: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['update:sourceParams']);

const { t, te } = useI18n();
const root = ref(null);
const hint = ref('');
const { bindings, status: catalogStatus } = useTemplateBindings('campaign');
const { options: systemVariables, status: variablesStatus } =
  useSystemVariables(
    bindings,
    computed(() => ({ contact: props.contact })),
    computed(() => props.inboxId),
    'campaign'
  );
const fieldLabel = (key, index) =>
  templateFieldLabel(
    key,
    index,
    bindings.value,
    (props.sourceTemplate || props.template)?.variable_bindings,
    t,
    te
  );
const update = (section, key, value) =>
  emit('update:sourceParams', {
    ...props.sourceParams,
    [section]: { ...props.sourceParams[section], [key]: value },
  });
const updateButton = (index, value) => {
  const buttons = [...props.sourceParams.buttons];
  buttons[index] = { ...buttons[index], parameter: value };
  emit('update:sourceParams', { ...props.sourceParams, buttons });
};
const advance = field => {
  const fields = [...root.value.querySelectorAll('[data-template-field]')];
  fields[fields.indexOf(field) + 1]?.focus();
};
const previewSources = computed(() =>
  [
    ...Object.values(props.sourceParams.header || {}),
    ...Object.values(props.sourceParams.body || {}),
    ...Object.values(props.sourceParams.buttons || {}).map(
      button => button.parameter
    ),
  ].filter(value => typeof value === 'string')
);

const component = type =>
  props.template && findComponentByType(props.template, type);
const sourceText = type =>
  findComponentByType(props.sourceTemplate || props.template, type)?.text || '';
const previewValues = type =>
  Object.fromEntries(
    Object.entries({
      ...buildTemplateParameters(props.template)?.[type],
      ...props.processedParams[type],
    }).map(([key, value]) => [
      key,
      props.sourceParams[type]?.[key]?.includes('{{')
        ? value
        : (props.sourceParams[type]?.[key] ?? value),
    ])
  );
const content = computed(() =>
  renderTemplatePreview(
    component(COMPONENT_TYPES.BODY)?.text ?? '',
    props.template
      ? Object.fromEntries(
          Object.entries(previewValues('body')).map(([key, value], index) => [
            key,
            value || fieldLabel(key, index),
          ])
        )
      : {}
  )
);
const templateSnapshot = computed(() => {
  const header = component(COMPONENT_TYPES.HEADER);
  return {
    name: props.template.name,
    category: props.template.category,
    header: header
      ? {
          ...header,
          text: renderTemplatePreview(
            header.text ?? '',
            previewValues('header')
          ),
        }
      : null,
    footer: renderTemplatePreview(
      component(COMPONENT_TYPES.FOOTER)?.text ?? '',
      props.processedParams.footer ?? {}
    ),
    buttons: buildTemplateButtonsSnapshot(
      props.template,
      props.processedParams
    ),
  };
});
const attachments = computed(() => {
  const mediaUrl = props.processedParams.header?.media_url;
  return mediaUrl
    ? [
        {
          fileType:
            component(COMPONENT_TYPES.HEADER).format === 'DOCUMENT'
              ? 'file'
              : component(COMPONENT_TYPES.HEADER).format.toLowerCase(),
          dataUrl: mediaUrl,
          fileName: props.processedParams.header?.media_name,
        },
      ]
    : [];
});
provideMessageContext({
  variant: computed(() => MESSAGE_VARIANTS.TEMPLATE),
  orientation: computed(() => ORIENTATION.RIGHT),
  content,
});
</script>

<template>
  <section
    ref="root"
    class="flex flex-col w-full gap-3.5 p-3.5 rounded-xl outline outline-1 -outline-offset-1 outline-n-weak"
  >
    <h2 class="text-center text-heading-2 text-n-slate-12">
      {{ t('CAMPAIGN.WHATSAPP.FORM.PREVIEW.TITLE') }}
    </h2>
    <VariablePreviewDiagnostics
      v-if="previewSources.some(text => text.includes('{{'))"
      :texts="previewSources"
      surface="campaign"
      outcome="campaign"
    />
    <template v-if="template">
      <div
        class="flex items-center justify-between gap-2 text-label-small text-n-slate-11"
      >
        <p v-if="contact" class="mb-0 min-w-0 truncate">
          {{
            t('CAMPAIGN.WHATSAPP.FORM.PREVIEW.CONTACT', { name: contact.name })
          }}
        </p>
        <span v-if="isLoading" class="shrink-0" aria-live="polite">{{
          t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.UPDATING')
        }}</span>
      </div>
      <p
        v-if="!contact"
        class="mb-0 text-center text-label-small text-n-slate-11"
      >
        {{
          t(
            hasError
              ? 'CAMPAIGN.WHATSAPP.FORM.PREVIEW.ERROR'
              : isLoading
                ? 'CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE.PREVIEW_LOADING'
                : !hasAudience
                  ? 'CAMPAIGN.WHATSAPP.FORM.PREVIEW.SELECT_AUDIENCE'
                  : 'CAMPAIGN.WHATSAPP.FORM.PREVIEW.NO_CONTACT'
          )
        }}
      </p>
      <div class="flex w-full justify-center">
        <div
          class="w-full max-w-[29rem] min-w-0 rounded-xl rounded-ee-sm p-3"
          :class="CHAT_SKIN.bubble.outgoing"
          data-campaign-preview-bubble
        >
          <WhatsappTemplateContent
            :content="content"
            :template="templateSnapshot"
            :attachments="attachments"
          >
            <template #header>
              <EditableBody
                v-if="sourceText(COMPONENT_TYPES.HEADER)"
                :text="sourceText(COMPONENT_TYPES.HEADER)"
                :values="previewValues('header')"
                :expressions="sourceParams.header || {}"
                :label-for="fieldLabel"
                :autofocus="false"
                :system-variables="systemVariables"
                :variables-status="variablesStatus"
                :bindings="bindings"
                :catalog-status="catalogStatus"
                :attempted="attempted"
                @change="(key, value) => update('header', key, value)"
                @select="(key, expression) => update('header', key, expression)"
                @advance="advance"
                @hint="hint = $event"
              />
            </template>
            <template #body>
              <EditableBody
                :text="sourceText(COMPONENT_TYPES.BODY)"
                :values="previewValues('body')"
                :expressions="sourceParams.body || {}"
                :label-for="fieldLabel"
                :autofocus="false"
                :system-variables="systemVariables"
                :variables-status="variablesStatus"
                :bindings="bindings"
                :catalog-status="catalogStatus"
                :attempted="attempted"
                @change="(key, value) => update('body', key, value)"
                @select="(key, expression) => update('body', key, expression)"
                @advance="advance"
                @hint="hint = $event"
              />
            </template>
            <template #button-label="{ index }">
              <EditableTemplateButton
                :index="index"
                :template="sourceTemplate || template"
                :params="sourceParams.buttons || {}"
                :values="processedParams.buttons"
                :label-for="fieldLabel"
                :system-variables="systemVariables"
                :variables-status="variablesStatus"
                :bindings="bindings"
                :catalog-status="catalogStatus"
                :attempted="attempted"
                @change="updateButton"
                @advance="advance"
                @hint="hint = $event"
              />
            </template>
          </WhatsappTemplateContent>
        </div>
      </div>
      <p class="mb-0 text-xs text-n-slate-11" aria-live="polite">{{ hint }}</p>
      <p class="mb-0 text-center text-label-small text-n-slate-11">
        {{ t('CAMPAIGN.WHATSAPP.FORM.PREVIEW.FOOTNOTE') }}
      </p>
    </template>
    <p v-else class="mb-0 text-center text-body-main text-n-slate-11">
      {{
        t(
          !template
            ? 'CAMPAIGN.WHATSAPP.FORM.PREVIEW.EMPTY_STATE'
            : hasError
              ? 'CAMPAIGN.WHATSAPP.FORM.PREVIEW.ERROR'
              : isLoading
                ? 'CAMPAIGN.WHATSAPP.CREATE.FORM.AUDIENCE.PREVIEW_LOADING'
                : !hasAudience
                  ? 'CAMPAIGN.WHATSAPP.FORM.PREVIEW.SELECT_AUDIENCE'
                  : 'CAMPAIGN.WHATSAPP.FORM.PREVIEW.NO_CONTACT'
        )
      }}
    </p>
  </section>
</template>
