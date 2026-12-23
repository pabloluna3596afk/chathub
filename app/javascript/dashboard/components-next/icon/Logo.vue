<script setup>
import { computed, useAttrs } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';

defineOptions({ inheritAttrs: false });
const attrs = useAttrs();
const globalConfig = useMapGetter('globalConfig/get');
const DEFAULT_THUMBNAIL = '/brand-assets/logo_thumbnail.svg';
const DEFAULT_DARK_THUMBNAIL = '/brand-assets/logo_thumbnail_dark.svg';

// Public logos have a one-year cache lifetime; keep the deployment version in the URL.
const withVersion = src => {
  const version =
    globalConfig.value?.gitSha || globalConfig.value?.appVersion || '1';
  return `${src}${src.includes('?') ? '&' : '?'}v=${encodeURIComponent(String(version).slice(0, 12))}`;
};
const logoThumbnailSrc = computed(() =>
  withVersion(globalConfig.value?.logoThumbnail || DEFAULT_THUMBNAIL)
);
const darkLogoThumbnailSrc = computed(() => {
  const configured = globalConfig.value?.logoThumbnail;
  return withVersion(
    configured && configured !== DEFAULT_THUMBNAIL
      ? configured
      : DEFAULT_DARK_THUMBNAIL
  );
});
</script>

<template>
  <img
    v-bind="attrs"
    :src="logoThumbnailSrc"
    :alt="attrs.alt || ''"
    class="dark:hidden"
  />
  <img
    v-bind="attrs"
    :src="darkLogoThumbnailSrc"
    :alt="attrs.alt || ''"
    class="hidden dark:block"
  />
</template>
