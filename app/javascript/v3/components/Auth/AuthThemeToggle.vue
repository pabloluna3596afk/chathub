<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { LocalStorage } from 'shared/helpers/localStorage';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { setColorTheme } from 'dashboard/helper/themeHelper';
import {
  CRM_RAISED_SURFACE,
  CRM_CONTROL_SQUARE,
} from 'dashboard/helper/crmSurface';

const { t } = useI18n();
const isDark = ref(false);
const label = computed(() =>
  isDark.value
    ? t('ONBOARDING_AUTH.THEME_LIGHT')
    : t('ONBOARDING_AUTH.THEME_DARK')
);
const sync = () => {
  isDark.value = document.body.classList.contains('dark');
};
const toggle = () => {
  LocalStorage.set(
    LOCAL_STORAGE_KEYS.COLOR_SCHEME,
    isDark.value ? 'light' : 'dark'
  );
  setColorTheme(window.matchMedia('(prefers-color-scheme: dark)').matches);
  sync();
};
onMounted(sync);
</script>

<template>
  <span class="group relative inline-flex shrink-0">
    <button
      type="button"
      data-testid="theme-toggle"
      :aria-label="label"
      class="inline-grid place-items-center rounded-lg text-crm-menu-text focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-brand dark:text-crm-menu-text-dark"
      :class="[CRM_RAISED_SURFACE, CRM_CONTROL_SQUARE]"
      @click="toggle"
    >
      <span
        :class="isDark ? 'i-lucide-sun' : 'i-lucide-moon'"
        class="size-4"
        aria-hidden="true"
      />
    </button>
    <span
      role="presentation"
      class="pointer-events-none absolute end-0 top-full z-20 mt-1 hidden whitespace-nowrap rounded-md bg-black px-2 py-1 text-xs font-normal text-white group-hover:block group-has-[:focus-visible]:block max-md:hidden"
    >
      {{ label }}
    </span>
  </span>
</template>
