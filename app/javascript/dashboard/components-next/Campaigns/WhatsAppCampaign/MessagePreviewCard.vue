<script setup>
import { computed } from 'vue';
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
import { provideMessageContext } from 'dashboard/components-next/message/provider';
import {
  MESSAGE_VARIANTS,
  ORIENTATION,
} from 'dashboard/components-next/message/constants';

const props = defineProps({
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
});

const { t } = useI18n();

const component = type =>
  props.template && findComponentByType(props.template, type);
const previewValues = type =>
  Object.fromEntries(
    Object.entries({
      ...buildTemplateParameters(props.template)?.[type],
      ...props.processedParams[type],
    }).map(([key, value]) => [
      key,
      value || t('CAMPAIGN.WHATSAPP.FORM.PREVIEW.MISSING_VALUE'),
    ])
  );
const content = computed(() =>
  renderTemplatePreview(
    component(COMPONENT_TYPES.BODY)?.text ?? '',
    props.template ? previewValues('body') : {}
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
    class="flex flex-col w-full gap-3.5 p-3.5 rounded-xl outline outline-1 -outline-offset-1 outline-n-weak"
  >
    <h2 class="text-center text-heading-2 text-n-slate-12">
      {{ t('CAMPAIGN.WHATSAPP.FORM.PREVIEW.TITLE') }}
    </h2>
    <template v-if="template && contact">
      <div
        class="flex items-center justify-between gap-2 text-label-small text-n-slate-11"
      >
        <p class="mb-0 min-w-0 truncate">
          {{
            t('CAMPAIGN.WHATSAPP.FORM.PREVIEW.CONTACT', { name: contact.name })
          }}
        </p>
        <span v-if="isLoading" class="shrink-0" aria-live="polite">{{
          t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.UPDATING')
        }}</span>
      </div>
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
          />
        </div>
      </div>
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
