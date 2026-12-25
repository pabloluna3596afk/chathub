<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import Button from 'dashboard/components-next/button/Button.vue';
import SupportAudioMode from './SupportAudioMode.vue';
import { CONTROL } from './supportTasks';

const props = defineProps({
  task: { type: Object, required: true },
  // The sentence below the name, when the setting changes what the task does.
  description: { type: String, default: '' },
});

const { t, locale } = useI18n();
const router = useRouter();
const { accountScopedRoute } = useAccount();
const spent = computed(() =>
  t('SUPPORT_TASKS.THIS_MONTH', {
    count: new Intl.NumberFormat(locale.value).format(
      Number(props.task.units) || 0
    ),
  })
);
const sentence = computed(() => props.description || props.task.description);
const hasControl = computed(() =>
  [CONTROL.AUDIO_MODE, CONTROL.ASSISTANT_SETTINGS].includes(props.task.control)
);
const alwaysLabel = computed(() =>
  props.task.mode === 'auto'
    ? t('SUPPORT_TASKS.ALWAYS_ACTIVE')
    : t('SUPPORT_TASKS.ALWAYS_AVAILABLE')
);
const goToAssistantSettings = () =>
  router.push(
    accountScopedRoute('captain_assistants_index', {
      navigationPath: 'captain_assistants_settings_system_index',
    })
  );
</script>

<template>
  <li
    class="border-0 border-b border-solid border-n-weak last:border-b-0 grid grid-cols-1 items-center gap-x-4 gap-y-1 px-5 py-2.5 sm:grid-cols-[minmax(0,1fr)_7rem_11rem]"
    :data-testid="`support-task-${task.feature}`"
  >
    <div class="min-w-0">
      <p class="m-0 text-sm font-medium leading-5 text-n-slate-12">
        {{ task.title }}
      </p>
      <p v-if="sentence" class="m-0 text-xs leading-4 text-n-slate-11">
        {{ sentence }}
      </p>
    </div>
    <div class="flex items-center gap-x-2 sm:contents">
      <span
        class="text-sm tabular-nums text-n-slate-11 sm:text-right"
        data-testid="spent"
      >
        {{ spent }}
      </span>
      <span
        v-if="!hasControl && task.mode !== 'other'"
        class="text-sm text-n-slate-9 sm:hidden"
        aria-hidden="true"
      >
        ·
      </span>
      <div
        class="flex min-w-0 text-sm text-n-slate-11 sm:justify-end"
        :class="hasControl ? 'ml-auto' : ''"
      >
        <slot name="control">
          <SupportAudioMode v-if="task.control === CONTROL.AUDIO_MODE" />
          <Button
            v-else-if="task.control === CONTROL.ASSISTANT_SETTINGS"
            sm
            intent="secondary"
            :label="t('SUPPORT_TASKS.PER_ASSISTANT')"
            @click="goToAssistantSettings"
          />
          <span
            v-else-if="task.control === CONTROL.INTEGRATION"
            data-testid="integration"
          >
            {{ t('SUPPORT_TASKS.ACTIVE_INTEGRATION') }}
          </span>
          <span v-else-if="task.mode !== 'other'" data-testid="always">{{
            alwaysLabel
          }}</span>
        </slot>
      </div>
    </div>
  </li>
</template>
