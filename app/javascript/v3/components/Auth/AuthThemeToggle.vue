<script setup>
import { computed, nextTick, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { LocalStorage } from 'shared/helpers/localStorage';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { setColorTheme } from 'dashboard/helper/themeHelper';
import Button from 'dashboard/components-next/button/Button.vue';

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
// The app sets the theme when it mounts, right after this button.
onMounted(() => {
  sync();
  nextTick(sync);
});
</script>

<template>
  <span class="group relative inline-flex shrink-0">
    <Button
      intent="secondary"
      size="sm"
      data-testid="theme-toggle"
      :aria-label="label"
      :icon="isDark ? 'i-lucide-sun' : 'i-lucide-moon'"
      @click="toggle"
    />
    <span
      role="presentation"
      class="pointer-events-none absolute end-0 top-full z-20 mt-1 hidden whitespace-nowrap rounded-md bg-black px-2 py-1 text-xs font-normal text-white group-hover:block group-has-[:focus-visible]:block max-md:hidden"
    >
      {{ label }}
    </span>
  </span>
</template>
