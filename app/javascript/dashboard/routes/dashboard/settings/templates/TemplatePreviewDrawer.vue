<script setup>
import { computed, nextTick, ref } from 'vue';
import {
  fillExamples,
  exampleSegments,
} from '../citas/calendarTemplatePreview';
import { useI18n } from 'vue-i18n';

import Button from 'dashboard/components-next/button/Button.vue';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import {
  TemplateNormalizer,
  TemplatePreview,
} from 'dashboard/components-next/template-preview';
import { PLATFORMS } from 'dashboard/services/TemplateConstants';
import WhatsAppBubble from 'dashboard/components-next/whatsapp/WhatsAppBubble.vue';
import {
  bubbleFromTemplate,
  variablesFromTemplate,
} from 'dashboard/components-next/whatsapp/bubbleFromTemplate';
import {
  formatTemplateLabel,
  formatTemplateLanguage,
  templateStatusClasses,
  templateTypeKey,
} from './templateUtils';

const props = defineProps({
  template: {
    type: Object,
    default: null,
  },
});

const emit = defineEmits(['correct', 'submit']);
const { t } = useI18n();
const META_TEMPLATE_MANAGER_URL =
  'https://business.facebook.com/latest/whatsapp_manager/message_templates';
const TWILIO_TEMPLATE_MANAGER_URL =
  'https://console.twilio.com/us1/develop/sms/content-editor';

const panelRef = ref(null);
const activeTemplate = ref(null);
const trigger = ref(null);

const platform = computed(() => props.template?.platform || PLATFORMS.WHATSAPP);
const normalizedTemplate = computed(() =>
  props.template
    ? TemplateNormalizer.normalize(props.template, platform.value)
    : null
);
const variables = computed(() => normalizedTemplate.value?.variables || {});
const bubble = computed(() =>
  props.template && platform.value === PLATFORMS.WHATSAPP
    ? bubbleFromTemplate(props.template, variablesFromTemplate(props.template))
    : null
);
const managementUrl = computed(() => {
  if (platform.value === PLATFORMS.TWILIO) {
    return TWILIO_TEMPLATE_MANAGER_URL;
  }

  return props.template?.inboxes?.some(
    inbox => inbox.provider === 'whatsapp_cloud'
  )
    ? META_TEMPLATE_MANAGER_URL
    : null;
});
const managementLabel = computed(() =>
  platform.value === PLATFORMS.TWILIO
    ? t('WHATSAPP_TEMPLATE_MGMT.MANAGE_IN_TWILIO')
    : t('WHATSAPP_TEMPLATE_MGMT.MANAGE_IN_META')
);
const statusLabel = computed(() =>
  props.template?.status?.toLowerCase() === 'unsubmitted'
    ? t('WHATSAPP_TEMPLATE_MGMT.STATUSES.UNSUBMITTED')
    : formatTemplateLabel(props.template?.status)
);
const open = async (element, appointment) => {
  trigger.value = element;
  activeTemplate.value = appointment || null;
  await nextTick();
  panelRef.value?.open();
};
const close = () => panelRef.value?.close();

defineExpose({ open, close });
</script>

<template>
  <SidePanel
    ref="panelRef"
    width="md"
    :title="activeTemplate?.title || template?.name"
    :description="
      activeTemplate
        ? $t('CITAS_SCREEN.PREVIEW_HINT')
        : $t('WHATSAPP_TEMPLATE_MGMT.PREVIEW.DESCRIPTION')
    "
    full-screen-on-mobile
    @close="trigger?.focus({ preventScroll: true })"
  >
    <div v-if="activeTemplate" class="flex flex-col gap-4">
      <div class="flex items-center gap-2">
        <span
          class="size-2 shrink-0 rounded-full"
          :class="
            activeTemplate.color === 'ruby'
              ? 'bg-n-ruby-9'
              : activeTemplate.color === 'amber'
                ? 'bg-n-amber-9'
                : activeTemplate.color === 'teal'
                  ? 'bg-n-teal-9'
                  : 'bg-n-slate-8'
          "
          aria-hidden="true"
        />
        <span class="text-body-main text-n-slate-12">{{
          activeTemplate.statusLabel
        }}</span>
      </div>
      <p v-if="activeTemplate.reason" class="m-0 text-body-main text-n-ruby-11">
        {{
          $t('CITAS_SCREEN.REJECT_REASON', { reason: activeTemplate.reason })
        }}
      </p>
      <p
        v-if="activeTemplate.key && activeTemplate.key !== 'reminder'"
        class="m-0 text-body-main text-n-slate-11"
      >
        {{ $t('CITAS_SIMPLE.PER_APPOINTMENT') }}
      </p>
      <p class="m-0 text-body-main text-n-slate-11">
        {{ $t('CITAS_SIMPLE.APPOINTMENT_VARIABLE') }}
      </p>
      <slot name="controls" :template="activeTemplate" />
      <p
        v-if="activeTemplate.state !== 'approved'"
        class="m-0 text-body-main text-n-slate-11"
      >
        {{ $t('CITAS_SIMPLE.WHILE_PENDING') }}
      </p>
      <div
        class="flex flex-wrap gap-2"
        :aria-label="$t('CITAS_SIMPLE.VARIABLES')"
      >
        <span
          v-for="token in ['nombre', 'cita', 'fecha', 'hora']"
          :key="token"
          class="rounded-md bg-n-alpha-2 px-2 py-1 text-xs text-n-slate-12"
          >{{ $t(`CALENDAR_INVITATION.VARIABLES.${token}`) }}</span
        >
      </div>
      <WhatsAppBubble
        :body="
          fillExamples(
            activeTemplate.preview?.body || '',
            activeTemplate.language || 'es'
          )
        "
        :body-segments="
          exampleSegments(
            activeTemplate.preview?.body || '',
            activeTemplate.language || 'es'
          )
        "
        :buttons="activeTemplate.preview?.buttons || []"
      />
      <Button
        v-if="activeTemplate.preview"
        intent="secondary"
        :label="$t('CITAS_SIMPLE.EDIT_TEMPLATE')"
        @click="emit('correct', activeTemplate.draftId)"
      />
    </div>
    <div v-else-if="template" class="flex flex-col gap-6">
      <WhatsAppBubble
        v-if="bubble"
        v-bind="bubble"
        class="w-full max-w-sm mx-auto"
      />
      <div
        v-else
        class="flex items-center justify-center px-6 py-10 border rounded-xl min-h-80 border-n-weak bg-n-alpha-1"
      >
        <TemplatePreview
          :template="template"
          :variables="variables"
          :platform="platform"
        />
      </div>

      <div>
        <h3 class="text-sm font-medium text-n-slate-12">
          {{ $t('WHATSAPP_TEMPLATE_MGMT.PREVIEW.DETAILS') }}
        </h3>
        <dl class="grid grid-cols-[8rem_1fr] gap-x-4 gap-y-3 mt-4 text-sm">
          <dt class="text-n-slate-10">
            {{ $t('WHATSAPP_TEMPLATE_MGMT.PREVIEW.STATUS') }}
          </dt>
          <dd>
            <span
              class="inline-flex px-2 py-0.5 text-xs font-medium rounded-md"
              :class="templateStatusClasses(template.status)"
            >
              {{ statusLabel }}
            </span>
          </dd>
          <dt class="text-n-slate-10">
            {{ $t('WHATSAPP_TEMPLATE_MGMT.PREVIEW.TYPE') }}
          </dt>
          <dd class="text-n-slate-12">
            {{
              $t(`WHATSAPP_TEMPLATE_MGMT.TYPES.${templateTypeKey(template)}`)
            }}
          </dd>
          <dt class="text-n-slate-10">
            {{ $t('WHATSAPP_TEMPLATE_MGMT.PREVIEW.CATEGORY') }}
          </dt>
          <dd class="text-n-slate-12">
            {{ formatTemplateLabel(template.category) }}
          </dd>
          <dt class="text-n-slate-10">
            {{ $t('WHATSAPP_TEMPLATE_MGMT.PREVIEW.LANGUAGE') }}
          </dt>
          <dd class="text-n-slate-12">
            {{ formatTemplateLanguage(template.language) }}
          </dd>
          <dt class="text-n-slate-10">
            {{ $t('WHATSAPP_TEMPLATE_MGMT.PREVIEW.INBOXES') }}
          </dt>
          <dd class="text-n-slate-12">{{ template.inboxNames }}</dd>
        </dl>
      </div>
    </div>

    <template v-if="activeTemplate?.canSubmit || managementUrl" #footer>
      <Button
        v-if="
          activeTemplate?.canSubmit &&
          ['unsent', 'failed', 'rejected'].includes(activeTemplate.state)
        "
        type="button"
        intent="primary"
        :label="$t('CITAS_SCREEN.SUBMIT.TITLE')"
        @click="emit('submit', activeTemplate.key)"
      />
      <a
        v-else-if="managementUrl"
        :href="managementUrl"
        target="_blank"
        rel="noopener noreferrer"
      >
        <Button
          class="w-full"
          :label="managementLabel"
          icon="i-lucide-external-link"
          trailing-icon
        />
      </a>
    </template>
  </SidePanel>
</template>
