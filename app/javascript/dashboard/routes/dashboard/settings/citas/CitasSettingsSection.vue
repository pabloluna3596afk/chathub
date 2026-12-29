<script setup>
import { ref, useId } from 'vue';
import SettingsToggleSection from 'dashboard/components-next/Settings/SettingsToggleSection.vue';
defineProps({
  title: { type: String, required: true },
  status: { type: String, default: '' },
  description: { type: String, default: '' },
  expanded: Boolean,
  step: { type: Number, default: null },
  connection: Boolean,
  healthy: Boolean,
  disabled: Boolean,
});
const emit = defineEmits(['toggle']);
const contentId = useId();
const trigger = ref(null);
defineExpose({ focus: () => trigger.value?.focus() });
</script>

<template>
  <SettingsToggleSection
    :header="title"
    hide-toggle
    compact
    class="min-w-0 bg-n-surface-1"
    :class="{ '[&>div:last-child]:hidden': !expanded }"
  >
    <template #headerRow>
      <div class="flex w-full items-center gap-2">
        <button
          ref="trigger"
          type="button"
          class="flex min-w-0 flex-1 items-center gap-3 rounded-xl px-3.5 py-3 text-start hover:bg-n-alpha-1 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand disabled:opacity-60"
          :aria-expanded="expanded"
          :aria-controls="contentId"
          :disabled="disabled"
          @click="emit('toggle')"
        >
          <span
            v-if="step"
            class="flex size-6 shrink-0 items-center justify-center rounded-full bg-n-brand text-sm font-medium text-white"
            aria-hidden="true"
            >{{ step }}</span
          >
          <span
            v-if="connection"
            class="size-2 shrink-0 rounded-full"
            :class="healthy ? 'bg-n-teal-9' : 'bg-n-amber-9'"
            aria-hidden="true"
          />
          <span
            class="flex min-w-0 flex-1 gap-1.5"
            :class="step ? 'flex-col' : 'flex-wrap items-center sm:gap-3'"
          >
            <span
              class="flex items-center gap-2 text-body-main font-medium text-n-slate-12"
              >{{ title
              }}<span
                v-if="status"
                class="rounded-md bg-n-alpha-2 px-2 py-0.5 text-xs font-normal text-n-slate-11"
                data-testid="settings-section-status"
                >{{ status }}</span
              ></span
            >
            <span
              v-if="description"
              class="min-w-0 break-words text-body-main text-n-slate-11"
              >{{ connection ? `? ${description}` : description }}</span
            >
          </span>
          <span
            :class="expanded ? 'i-lucide-chevron-up' : 'i-lucide-chevron-right'"
            class="size-3.5 shrink-0 text-n-slate-11"
            aria-hidden="true"
          />
        </button>
        <div v-if="$slots.actions" class="shrink-0 pe-3.5">
          <slot name="actions" :content-id="contentId" :expanded="expanded" />
        </div>
      </div>
    </template>
    <template #editor>
      <div
        v-show="expanded"
        :id="contentId"
        class="flex min-w-0 flex-col gap-3 p-3.5"
        role="region"
        :aria-label="title"
      >
        <slot />
      </div>
    </template>
  </SettingsToggleSection>
</template>
