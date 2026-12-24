<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';

const props = defineProps({
  steps: { type: Array, required: true },
  // 1-based position of the step on screen.
  current: { type: Number, required: true },
});

const { t } = useI18n();

const items = computed(() =>
  props.steps.map((label, index) => ({
    label,
    number: index + 1,
    isDone: index + 1 < props.current,
    isCurrent: index + 1 === props.current,
    isLast: index === props.steps.length - 1,
  }))
);

// Only the step that was just completed moves. Most flows remount this on every
// route, so the first render counts as moving forward.
const justDone = ref(props.current - 1);
watch(
  () => props.current,
  (current, previous) => {
    justDone.value = current > previous ? current - 1 : 0;
  }
);
</script>

<template>
  <ol class="m-0 flex list-none p-0">
    <li
      v-for="step in items"
      :key="step.number"
      :aria-current="step.isCurrent ? 'step' : undefined"
      class="relative flex flex-col gap-1.5"
      :class="
        step.isLast
          ? 'shrink-0'
          : 'min-w-0 flex-1 sm:min-w-[8.25rem] sm:flex-none'
      "
    >
      <span class="flex items-center" aria-hidden="true">
        <span
          class="relative grid size-[1.375rem] shrink-0 place-items-center rounded-full text-xs font-semibold leading-none tabular-nums"
          :class="
            step.isDone || step.isCurrent
              ? 'border-2 border-n-blue-11 text-n-blue-11 dark:border-n-brand'
              : 'border-[1.5px] border-n-slate-6 text-n-slate-10'
          "
        >
          <span
            v-if="step.isDone"
            class="absolute -inset-0.5 grid place-items-center rounded-full bg-n-blue-11 text-white dark:bg-n-brand"
            :class="{
              'motion-safe:animate-[step-done_200ms_ease-out]':
                step.number === justDone,
            }"
          >
            <Icon icon="i-lucide-check" class="size-3.5" />
          </span>
          <template v-else>{{ step.number }}</template>
        </span>
        <span
          v-if="!step.isLast"
          class="mx-1.5 h-0.5 flex-1 overflow-hidden rounded-full bg-n-slate-6"
        >
          <span
            v-if="step.isDone"
            class="block h-full origin-left rounded-full bg-n-blue-11 dark:bg-n-brand rtl:origin-right"
            :class="{
              'motion-safe:animate-[step-line_200ms_ease-out]':
                step.number === justDone,
            }"
          />
        </span>
      </span>
      <!-- Phones only have room for the name of the current step. -->
      <span
        class="whitespace-nowrap text-[0.8125rem] leading-5"
        :class="[
          step.isCurrent ? 'font-medium' : 'max-sm:sr-only',
          step.isDone || step.isCurrent ? 'text-n-slate-12' : 'text-n-slate-10',
          { 'sm:pe-4': !step.isLast },
        ]"
      >
        {{ step.label }}
        <span v-if="step.isDone" class="sr-only">
          {{ t('GENERAL.ACCESSIBILITY.STEP_DONE') }}
        </span>
      </span>
    </li>
  </ol>
</template>
