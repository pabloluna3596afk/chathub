<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store.js';
import { portalLocaleName } from 'dashboard/helper/portalHelper.js';

import LocalesPage from 'dashboard/components-next/HelpCenter/Pages/LocalePage/LocalesPage.vue';

const route = useRoute();
const { locale: uiLocale } = useI18n();

const getPortalBySlug = useMapGetter('portals/portalBySlug');

const portal = computed(() => getPortalBySlug.value(route.params.portalSlug));

const allowedLocales = computed(() => {
  if (!portal.value) {
    return [];
  }
  const { allowed_locales: allAllowedLocales } = portal.value.config;
  return allAllowedLocales.map(locale => {
    return {
      id: locale?.code,
      name: portalLocaleName(locale?.code, uiLocale.value),
      code: locale?.code,
      isDraft: locale?.draft || false,
      articlesCount: locale?.articles_count || 0,
      categoriesCount: locale?.categories_count || 0,
    };
  });
});
</script>

<template>
  <LocalesPage :locales="allowedLocales" :portal="portal" />
</template>
