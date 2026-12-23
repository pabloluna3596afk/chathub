<script setup>
import { computed, nextTick, onMounted, provide, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import PlansAPI from 'dashboard/api/plans';
import Button from 'dashboard/components-next/button/Button.vue';
import OverlayScrollArea from 'dashboard/components-next/OverlayScrollArea.vue';
import AuthThemeToggle from 'v3/components/Auth/AuthThemeToggle.vue';
import {
  AUTH_COMPACT_LINK_CLASS,
  AUTH_COMPACT_BUTTON_CLASS,
} from 'v3/components/Auth/authStyles';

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
const { accountId, currentAccount } = useAccount();
const plan = ref(null);
const planNote = computed(() => {
  if (!plan.value) return '';
  return Number(plan.value.price_monthly) === 0
    ? t('ONBOARDING_THREE.DEFAULT_PLAN_FREE')
    : t('ONBOARDING_THREE.DEFAULT_PLAN_NAMED', { plan: plan.value.name });
});
const loadPlan = async () => {
  try {
    const { data } = await PlansAPI.get(accountId.value);
    plan.value =
      data.find(item => item.id === currentAccount.value?.plan_id) || null;
  } catch {
    plan.value = null;
  }
};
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
const scrollArea = ref(null);
const scroller = computed(() => scrollArea.value?.viewport);
const heading = ref(null);
provide('comboboxBoundary', scroller);
const focusHeading = () =>
  nextTick(() => {
    scroller.value.scrollTop = 0;
    heading.value.focus({ preventScroll: true });
  });
onMounted(focusHeading);
onMounted(loadPlan);
watch(() => props.current, focusHeading);
</script>

<template>
  <main
    class="flex h-dvh min-h-0 flex-col overflow-hidden bg-crm-menu-light dark:bg-crm-menu-dark text-crm-menu-strong dark:text-crm-menu-strong-dark"
  >
    <header class="shrink-0 py-3.5">
      <div
        class="mx-auto flex w-full max-w-[55rem] items-center justify-between gap-5 px-5"
      >
        <img
          :src="logo"
          :alt="config.installationName"
          class="h-6 w-auto max-w-32 object-contain dark:hidden"
          @error="logoFailed = true"
        />
        <img
          :src="logoDark"
          :alt="config.installationName"
          class="hidden h-6 w-auto max-w-32 object-contain dark:block"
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
            class="space-y-1 text-xs"
            :class="
              current >= index + 1
                ? 'text-crm-menu-strong dark:text-crm-menu-strong-dark'
                : 'text-crm-menu-text dark:text-crm-menu-text-dark'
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
        <AuthThemeToggle />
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
    <OverlayScrollArea
      ref="scrollArea"
      class="min-h-0 flex-1 px-4 lg:px-0"
      data-testid="onboarding-scroll-content"
    >
      <div
        class="mx-auto grid items-start gap-7 pb-8 pt-2 lg:px-5 lg:pt-[1.625rem]"
        :class="
          $slots.preview
            ? 'max-w-[55rem] lg:grid-cols-[minmax(0,28.75rem)_minmax(0,22rem)]'
            : 'max-w-[35rem]'
        "
      >
        <div class="min-w-0">
          <header class="mb-[1.125rem] space-y-0.5">
            <h1
              ref="heading"
              tabindex="-1"
              class="m-0 text-[1.1875rem] font-semibold leading-[1.625rem] outline-none"
            >
              {{ title }}
            </h1>
            <p
              v-if="subtitle"
              class="m-0 text-[0.8125rem] leading-[1.125rem] text-crm-menu-text dark:text-crm-menu-text-dark"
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
              :class="AUTH_COMPACT_LINK_CLASS"
              :aria-disabled="backDisabled"
              :tabindex="backDisabled ? -1 : undefined"
              data-testid="onboarding-back"
              @click.capture="backDisabled && $event.preventDefault()"
            >
              {{ t('ONBOARDING_AUTH.BACK') }}
            </RouterLink>
            <Button
              v-else-if="$slots.back"
              size="sm"
              :class="AUTH_COMPACT_BUTTON_CLASS"
              intent="secondary"
              :disabled="backDisabled"
              @click="emit('back')"
            >
              <slot name="back" />
            </Button>
          </footer>
          <p
            v-if="planNote"
            class="mt-4 text-xs leading-5 text-crm-menu-text dark:text-crm-menu-text-dark"
          >
            {{ planNote }}
          </p>
        </div>
        <aside
          v-if="$slots.preview"
          class="min-w-0 lg:sticky lg:top-4"
          :aria-label="t('ONBOARDING_LAYOUT.PREVIEW')"
        >
          <slot name="preview" />
        </aside>
      </div>
    </OverlayScrollArea>
  </main>
</template>
