<script setup>
import Button from 'dashboard/components-next/button/Button.vue';
import LoadErrorNotice from 'next/LoadErrorNotice.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import { usePolicy } from 'dashboard/composables/usePolicy';
import {
  ROLES,
  CONVERSATION_PERMISSIONS,
} from 'dashboard/constants/permissions';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { groupAttributesByCategory } from 'dashboard/helper/attributeCategoryGroups';

import ContactCustomAttributeItem from 'dashboard/components-next/Contacts/ContactsSidebar/ContactCustomAttributeItem.vue';
import { includesText } from 'shared/helpers/textSearch';

const props = defineProps({
  appointmentEvents: { type: Array, default: null },
  compact: { type: Boolean, default: false },
  selectedContact: {
    type: Object,
    default: null,
  },
});

const { t } = useI18n();
const store = useStore();
const attributeFlags = useMapGetter('attributes/getUIFlags');

const { uiSettings, isContactSidebarItemOpen, toggleSidebarUIState } =
  useUISettings();

const contactAttributes = useMapGetter('attributes/getContactAttributes') || [];

const searchQuery = ref('');
const showUnused = ref(false);
const { isFeatureFlagEnabled, checkPermissions } = usePolicy();
const appointmentKeys = [
  'ultima_cita',
  'proxima_cita',
  'proxima_cita_titulo',
  'total_citas',
  'estado_proxima_cita',
  'citas_canceladas',
];
const isCalendarAttribute = attribute =>
  attribute.managedBy === 'calendar' ||
  appointmentKeys.includes(attribute.attributeKey);
const upcomingEvent = computed(
  () =>
    props.appointmentEvents
      ?.filter(
        event =>
          !event.deleted &&
          event.appointment_status !== 'cancelled' &&
          new Date(event.start).getTime() > Date.now()
      )
      .sort((a, b) => new Date(a.start) - new Date(b.start) || a.id - b.id)[0]
);
const eventAttributeValues = computed(() => {
  const event = upcomingEvent.value;
  if (!event || !Object.hasOwn(event, 'read_only')) return {};
  return {
    proxima_cita_titulo: event.summary,
    estado_proxima_cita: event.appointment_status,
  };
});
const eventContentKeys = ['proxima_cita_titulo', 'estado_proxima_cita'];
const visibleAttributes = computed(() =>
  contactAttributes.value.filter(
    attribute =>
      !isCalendarAttribute(attribute) ||
      (isFeatureFlagEnabled(FEATURE_FLAGS.CALENDAR) &&
        checkPermissions([...ROLES, ...CONVERSATION_PERMISSIONS]) &&
        (!props.compact ||
          !eventContentKeys.includes(attribute.attributeKey) ||
          Object.hasOwn(eventAttributeValues.value, attribute.attributeKey)))
  )
);
const hasValue = (key, custom) =>
  custom[key] !== null && custom[key] !== undefined && custom[key] !== '';

const hasContactAttributes = computed(
  () => visibleAttributes.value?.length > 0
);

const processContactAttributes = (
  attributes,
  customAttributes,
  filterCondition
) => {
  if (!attributes.length || !customAttributes) {
    return [];
  }

  return attributes.reduce((result, attribute) => {
    const { attributeKey } = attribute;
    const meetsCondition = filterCondition(attributeKey, customAttributes);

    if (meetsCondition) {
      result.push({
        ...attribute,
        value:
          props.compact &&
          isCalendarAttribute(attribute) &&
          eventContentKeys.includes(attributeKey)
            ? eventAttributeValues.value[attributeKey]
            : (customAttributes[attributeKey] ?? ''),
      });
    }

    return result;
  }, []);
};

const sortAttributesOrder = computed(
  () =>
    uiSettings.value.conversation_elements_order_conversation_contact_panel ??
    []
);

const sortByUISettings = attributes => {
  const order = sortAttributesOrder.value;
  if (!order?.length) return attributes;

  const orderMap = new Map(order.map((key, index) => [key, index]));

  return [...attributes].sort((a, b) => {
    const aPos = orderMap.get(a.attributeKey) ?? Infinity;
    const bPos = orderMap.get(b.attributeKey) ?? Infinity;
    return aPos - bPos;
  });
};

const usedAttributes = computed(() => {
  const attributes = processContactAttributes(
    visibleAttributes.value,
    props.selectedContact?.customAttributes || {},
    (key, custom) => hasValue(key, custom)
  );

  return sortByUISettings(attributes);
});

const unusedAttributes = computed(() => {
  const attributes = processContactAttributes(
    visibleAttributes.value,
    props.selectedContact?.customAttributes || {},
    (key, custom) => !hasValue(key, custom)
  );

  return sortByUISettings(attributes);
});

const filteredUnusedAttributes = computed(() => {
  return unusedAttributes.value?.filter(attribute =>
    includesText(attribute.attributeDisplayName, searchQuery.value)
  );
});

const categoryOpenKey = slug => `contact_attr_category_open_${slug}`;

const isCategoryOpen = slug => {
  const key = categoryOpenKey(slug);
  if (uiSettings.value[key] === undefined) return true;
  return isContactSidebarItemOpen(key);
};

const toggleCategoryOpen = slug => toggleSidebarUIState(categoryOpenKey(slug));

const usedCategoryGroups = computed(() =>
  groupAttributesByCategory(usedAttributes.value, {
    uncategorizedLabel: t('CUSTOM_ATTRIBUTES.UNCATEGORIZED'),
  })
);

const unusedCategoryGroups = computed(() =>
  groupAttributesByCategory(filteredUnusedAttributes.value, {
    uncategorizedLabel: t('CUSTOM_ATTRIBUTES.UNCATEGORIZED'),
  })
);

const showUsedCategoryFolders = computed(
  () => usedCategoryGroups.value.length > 1
);

const unusedAttributesCount = computed(() => unusedAttributes.value?.length);
const hasNoUnusedAttributes = computed(() => unusedAttributesCount.value === 0);
const hasNoUsedAttributes = computed(() => usedAttributes.value.length === 0);
</script>

<template>
  <LoadErrorNotice
    v-if="attributeFlags.hasFetchError"
    :title="t('CONTACTS_LAYOUT.DETAILS.LOAD_ERROR')"
    compact
    @retry="store.dispatch('attributes/get')"
  />
  <div v-else-if="attributeFlags.isFetching" class="flex justify-center p-4">
    <Spinner />
  </div>
  <div
    v-else-if="hasContactAttributes"
    class="flex min-w-0 flex-col gap-3"
    :class="{ 'px-6': !compact }"
  >
    <div v-if="!hasNoUsedAttributes" class="flex flex-col gap-2">
      <template v-if="showUsedCategoryFolders">
        <div
          v-for="group in usedCategoryGroups"
          :key="group.key"
          class="flex flex-col gap-1"
        >
          <button
            type="button"
            class="flex w-full items-center gap-1.5 px-1 py-1.5 rounded-md text-start hover:bg-n-alpha-2"
            @click="toggleCategoryOpen(group.slug)"
          >
            <span
              class="i-lucide-chevron-down size-3.5 text-n-slate-11 transition-transform shrink-0"
              :class="{ '-rotate-90': !isCategoryOpen(group.slug) }"
            />
            <span class="text-sm font-medium text-n-slate-11 truncate">
              {{
                t('CONTACTS_LAYOUT.SIDEBAR.ATTRIBUTES.CATEGORY_COUNT', {
                  title: group.title,
                  count: group.attributes.length,
                })
              }}
            </span>
          </button>
          <div
            v-show="isCategoryOpen(group.slug)"
            class="flex flex-col gap-2 ps-1"
          >
            <ContactCustomAttributeItem
              v-for="attribute in group.attributes"
              :key="attribute.id"
              is-editing-view
              :attribute="attribute"
              :compact="compact"
            />
          </div>
        </div>
      </template>
      <template v-else>
        <ContactCustomAttributeItem
          v-for="attribute in usedAttributes"
          :key="attribute.id"
          is-editing-view
          :attribute="attribute"
          :compact="compact"
        />
      </template>
    </div>
    <Button
      v-if="!hasNoUnusedAttributes"
      intent="link"
      size="sm"
      :label="
        t('CONTACTS_LAYOUT.DETAILS.SHOW_EMPTY_ATTRIBUTES', {
          count: unusedAttributesCount,
        })
      "
      :aria-expanded="showUnused || !compact"
      @click="showUnused = !showUnused"
    />
    <div v-if="showUnused || !compact" class="flex flex-col gap-3">
      <SearchInput
        v-if="!hasNoUnusedAttributes"
        v-model="searchQuery"
        :placeholder="
          t('CONTACTS_LAYOUT.SIDEBAR.ATTRIBUTES.SEARCH_PLACEHOLDER')
        "
        size="sm"
      />
      <div
        v-if="filteredUnusedAttributes.length === 0 && !hasNoUnusedAttributes"
        class="flex items-center justify-start h-11"
      >
        <p class="text-sm text-n-slate-11">
          {{ t('CONTACTS_LAYOUT.SIDEBAR.ATTRIBUTES.NO_ATTRIBUTES') }}
        </p>
      </div>
      <div v-if="!hasNoUnusedAttributes" class="flex flex-col gap-2">
        <div
          v-for="group in unusedCategoryGroups"
          :key="`unused-${group.key}`"
          class="flex flex-col gap-1"
        >
          <p
            v-if="unusedCategoryGroups.length > 1"
            class="text-xs font-medium text-n-slate-10 px-1"
          >
            {{ group.title }}
          </p>
          <ContactCustomAttributeItem
            v-for="attribute in group.attributes"
            :key="attribute.id"
            :attribute="attribute"
            :compact="compact"
          />
        </div>
      </div>
    </div>
  </div>
  <p v-else class="px-6 py-10 text-sm leading-6 text-center text-n-slate-11">
    {{ t('CONTACTS_LAYOUT.SIDEBAR.ATTRIBUTES.EMPTY_STATE') }}
  </p>
</template>
