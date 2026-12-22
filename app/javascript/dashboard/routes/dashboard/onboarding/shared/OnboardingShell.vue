<script setup>
import { computed, nextTick, onMounted, provide, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import { AUTH_LINK_CLASS } from 'v3/components/Auth/authStyles';

const props = defineProps({
  current: { type: Number, required: true },
  title: { type: String, required: true },
  subtitle: { type: String, default: '' },
  backTo: { type: Object, default: null },
  backDisabled: Boolean,
});
const emit = defineEmits(['back']);
const { t } = useI18n();
const config = useMapGetter('globalConfig/get');
const logoFailed = ref(false);
const logoDarkFailed = ref(false);
const logo = computed(() =>
  !logoFailed.value && config.value.logo
    ? config.value.logo
    : '/brand-assets/logo.svg'
);
const logoDark = computed(() =>
  !logoDarkFailed.value && config.value.logoDark
    ? config.value.logoDark
    : '/brand-assets/logo_dark.svg'
);
const steps = computed(() => [
  t('ONBOARDING_LAYOUT.STEPS.BUSINESS'),
  t('ONBOARDING_LAYOUT.STEPS.ASSISTANT'),
  t('ONBOARDING_LAYOUT.STEPS.WHATSAPP'),
]);
const scroller = ref(null);
const heading = ref(null);
provide('comboboxBoundary', scroller);
const focusHeading = () =>
  nextTick(() => {
    scroller.value.scrollTop = 0;
    heading.value.focus({ preventScroll: true });
  });
onMounted(focusHeading);
watch(() => props.current, focusHeading);
</script>

<template>
  <main
    class="flex h-dvh min-h-0 flex-col overflow-hidden bg-n-slate-2 text-n-slate-12"
  >
    <header class="shrink-0 px-4 py-5 sm:px-8">
      <div
        class="mx-auto flex max-w-[56rem] items-center justify-between gap-5"
      >
        <img
          :src="logo"
          :alt="config.installationName"
          class="h-6 w-auto max-w-32 dark:hidden"
          @error="logoFailed = true"
        />
        <img
          :src="logoDark"
          :alt="config.installationName"
          class="hidden h-6 w-auto max-w-32 dark:block"
          @error="logoDarkFailed = true"
        />
        <ol
          class="m-0 flex list-none gap-3 p-0"
          :aria-label="t('ONBOARDING_AUTH.PROGRESS')"
        >
          <li
            v-for="(step, index) in steps"
            :key="step"
            :aria-current="current === index + 1 ? 'step' : undefined"
            class="space-y-2 text-xs"
            :class="
              current >= index + 1 ? 'text-n-slate-12' : 'text-n-slate-11'
            "
          >
            <span class="hidden sm:block">{{ step }}</span>
            <span
              class="block h-1 w-6 rounded-full sm:w-full"
              :class="current >= index + 1 ? 'bg-n-brand' : 'bg-n-slate-5'"
              aria-hidden="true"
            />
          </li>
        </ol>
        <span
          role="progressbar"
          class="sr-only"
          :aria-label="t('ONBOARDING_AUTH.PROGRESS')"
          :aria-valuenow="current"
          :aria-valuemin="1"
          :aria-valuemax="3"
          :aria-valuetext="steps[current - 1]"
        />
      </div>
    </header>
    <div
      ref="scroller"
      class="min-h-0 flex-1 overflow-y-auto overscroll-y-contain px-4 pb-8 sm:px-8"
      data-testid="onboarding-scroll-content"
    >
      <div
        class="mx-auto grid max-w-[56rem] items-start gap-7 pt-2 lg:grid-cols-[minmax(0,30rem)_minmax(0,22rem)] lg:gap-10 lg:pt-7"
      >
        <div class="min-w-0">
          <header class="mb-6 space-y-2">
            <h1
              ref="heading"
              tabindex="-1"
              class="m-0 text-xl font-semibold leading-6 outline-none"
            >
              {{ title }}
            </h1>
            <p
              v-if="subtitle"
              class="m-0 text-[0.8125rem] leading-5 text-n-slate-11"
            >
              {{ subtitle }}
            </p>
            <slot name="intro" />
          </header>
          <slot />
          <footer class="mt-6 flex flex-wrap items-center gap-4">
            <div class="min-w-0 flex-1 space-y-2"><slot name="footer" /></div>
            <RouterLink
              v-if="backTo"
              :to="backTo"
              :class="AUTH_LINK_CLASS"
              :aria-disabled="backDisabled"
              :tabindex="backDisabled ? -1 : undefined"
              data-testid="onboarding-back"
              @click.capture="backDisabled && $event.preventDefault()"
            >
              {{ t('ONBOARDING_AUTH.BACK') }}
            </RouterLink>
            <Button
              v-else-if="$slots.back"
              intent="secondary"
              :disabled="backDisabled"
              @click="emit('back')"
            >
              <slot name="back" />
            </Button>
          </footer>
          <p class="mt-4 text-xs leading-5 text-n-slate-11">
            {{ t('ONBOARDING_THREE.DEFAULT_PLAN') }}
          </p>
        </div>
        <aside
          class="min-w-0 lg:sticky lg:top-4"
          :aria-label="t('ONBOARDING_LAYOUT.PREVIEW')"
        >
          <slot name="preview" />
        </aside>
      </div>
    </div>
  </main>
</template>
