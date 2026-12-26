<script setup>
import { computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useMapGetter, useStore } from 'dashboard/composables/store.js';
import { portalLocaleName } from 'dashboard/helper/portalHelper.js';

import CategoriesPage from 'dashboard/components-next/HelpCenter/Pages/CategoryPage/CategoriesPage.vue';

const store = useStore();
const route = useRoute();
const { locale: uiLocale } = useI18n();

const categories = useMapGetter('categories/allCategoriesSortedByPosition');

const selectedPortalSlug = computed(() => route.params.portalSlug);
const getPortalBySlug = useMapGetter('portals/portalBySlug');

const isFetching = useMapGetter('categories/isFetching');

const portal = computed(() => getPortalBySlug.value(selectedPortalSlug.value));

const allowedLocales = computed(() => {
  if (!portal.value) {
    return [];
  }
  const { allowed_locales: allAllowedLocales } = portal.value.config;
  return allAllowedLocales.map(locale => {
    return {
      id: locale.code,
      name: portalLocaleName(locale.code, uiLocale.value),
      code: locale.code,
    };
  });
});

const fetchCategoriesByPortalSlugAndLocale = async localeCode => {
  await store.dispatch('categories/index', {
    portalSlug: selectedPortalSlug.value,
    locale: localeCode,
  });
};

const updateMeta = async localeCode => {
  return store.dispatch('portals/show', {
    portalSlug: selectedPortalSlug.value,
    locale: localeCode,
  });
};

const fetchCategories = async localeCode => {
  await fetchCategoriesByPortalSlugAndLocale(localeCode);
  await updateMeta(localeCode);
};

onMounted(() => {
  fetchCategoriesByPortalSlugAndLocale(route.params.locale);
});
</script>

<template>
  <CategoriesPage
    :categories="categories"
    :is-fetching="isFetching"
    :allowed-locales="allowedLocales"
    @fetch-categories="fetchCategories"
  />
</template>
