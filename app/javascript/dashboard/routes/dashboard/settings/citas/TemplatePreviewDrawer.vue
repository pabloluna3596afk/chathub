<script setup>
import { computed, nextTick, ref } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import WhatsAppBubble from 'dashboard/components-next/whatsapp/WhatsAppBubble.vue';
import { fillExamples, exampleSegments } from './calendarTemplatePreview';

const emit = defineEmits(['correct', 'submit']);
const panel = ref(null);
const trigger = ref(null);
const activeTemplate = ref(null);
const currentName = computed(() => activeTemplate.value?.title || '');
const open = async (element, template) => {
  trigger.value = element;
  activeTemplate.value = template;
  await nextTick();
  panel.value?.open();
};
const close = () => panel.value?.close();
const restoreFocus = () => trigger.value?.focus({ preventScroll: true });
defineExpose({ open, close });
</script>

<template>
  <SidePanel
    ref="panel"
    width="md"
    full-screen-on-mobile
    :title="currentName"
    :description="$t('CITAS_SCREEN.PREVIEW_HINT')"
    @close="restoreFocus"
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
      <div class="flex flex-col gap-1.5">
        <h4 class="text-body-main font-medium text-n-slate-12">
          {{ $t('CITAS_SIMPLE.TEMPLATE_TEXT') }}
        </h4>
        <p class="m-0 whitespace-pre-wrap text-body-main text-n-slate-11">
          {{ activeTemplate.preview?.body || '' }}
        </p>
      </div>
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
    <template #footer>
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
    </template>
  </SidePanel>
</template>
