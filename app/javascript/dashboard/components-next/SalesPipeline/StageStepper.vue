<script setup>
import { computed } from 'vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
const props = defineProps({
  includeWon: { type: Boolean, default: false },
  stages: { type: Array, required: true },
  stageId: { type: Number, required: true },
  disabled: { type: Boolean, default: false },
  brandProgress: { type: Boolean, default: false },
});
const emit = defineEmits(['move', 'win']);
const openStages = computed(() =>
  props.stages.filter(
    stage => stage.kind === 'open' || (props.includeWon && stage.kind === 'won')
  )
);
const activeColor = computed(
  () =>
    ({
      slate: 'bg-n-slate-9',
      blue: 'bg-n-blue-9',
      iris: 'bg-n-iris-9',
      amber: 'bg-n-amber-9',
      teal: 'bg-n-teal-9',
      ruby: 'bg-n-ruby-9',
    })[props.stages.find(stage => stage.id === props.stageId)?.color] ||
    'bg-n-blue-9'
);
const currentIndex = computed(() =>
  openStages.value.findIndex(stage => stage.id === props.stageId)
);
const select = (stage, event) => {
  if (props.disabled) return;
  event.currentTarget.focus();
  if (stage.kind === 'won') emit('win');
  else emit('move', stage.id);
};
const navigate = (event, index) => {
  if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) return;
  event.preventDefault();
  if (props.disabled) return;
  const length = openStages.value.length;
  let next = (index + (event.key === 'ArrowLeft' ? -1 : 1) + length) % length;
  if (event.key === 'Home') next = 0;
  if (event.key === 'End') next = length - 1;
  select(openStages.value[next], {
    currentTarget: event.currentTarget.parentElement.children[next],
  });
};
</script>

<template>
  <div
    role="radiogroup"
    :aria-label="$t('SALES_PIPELINE.MOVE')"
    class="flex min-w-0 gap-1"
  >
    <button
      v-for="(stage, index) in openStages"
      :key="stage.id"
      v-tooltip.bottom="{
        content: stage.name,
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      }"
      type="button"
      role="radio"
      :aria-label="stage.name"
      :aria-checked="stage.id === stageId"
      :tabindex="index === currentIndex ? 0 : -1"
      :aria-disabled="disabled"
      class="flex h-8 flex-1 min-w-0 items-center !px-0 rounded focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-blue-9 aria-disabled:opacity-50"
      @click="select(stage, $event)"
      @keydown="navigate($event, index)"
    >
      <span
        class="block h-[0.3125rem] w-full rounded-full"
        :class="
          index <= currentIndex
            ? brandProgress
              ? 'bg-n-blue-9'
              : activeColor
            : 'bg-n-slate-5'
        "
      />
    </button>
  </div>
</template>
