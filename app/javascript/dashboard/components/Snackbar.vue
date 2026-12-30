<script setup>
import Button from 'dashboard/components-next/button/Button.vue';

defineProps({
  message: { type: String, default: '' },
  action: { type: Object, default: null },
});

const actionClass =
  'shrink-0 cursor-pointer select-none rounded-md px-2 py-1 font-medium text-n-snackbar-action hover:bg-white/10 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-snackbar-action';
</script>

<template>
  <div>
    <div
      class="shadow-sm bg-n-slate-12 dark:bg-n-slate-7 rounded-lg items-center gap-3 inline-flex mb-2 max-w-[25rem] min-h-[1.875rem] min-w-[15rem] px-6 py-3 text-left"
    >
      <div class="text-sm font-medium text-white dark:text-white">
        {{ message }}
      </div>
      <div v-if="action" class="flex shrink-0 items-center text-sm">
        <router-link
          v-if="action.type == 'link'"
          :to="action.to"
          :class="actionClass"
        >
          {{ action.message }}
        </router-link>
        <Button
          v-else-if="action.type === 'callback'"
          intent="tertiary"
          class="!text-n-snackbar-action hover:enabled:!text-n-snackbar-action hover:enabled:!bg-white/10 focus-visible:!ring-n-snackbar-action focus-visible:!ring-offset-transparent"
          @click="action.onClick"
        >
          {{ action.message }}
        </Button>
      </div>
    </div>
  </div>
</template>
