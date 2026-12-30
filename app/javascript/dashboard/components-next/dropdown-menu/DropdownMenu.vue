<script setup>
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import { ref, computed, onMounted, watch, inject } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  CHAT_ACTION_MENU_CLASS,
  CHAT_ACTION_MENU_SEPARATOR_CLASS,
} from 'dashboard/helper/chatActionMenu';

import Icon from 'dashboard/components-next/icon/Icon.vue';
import EmojiIcon from 'dashboard/components-next/emoji-icon-picker/EmojiIcon.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import TeamIcon from 'next/TeamIcon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import OverlayScrollArea from 'dashboard/components-next/OverlayScrollArea.vue';
import MenuItem from './MenuItem.vue';
import { includesText } from 'shared/helpers/textSearch';

const props = defineProps({
  chatMenu: { type: Boolean, default: false },
  actionMenu: { type: Boolean, default: false },
  menuItems: {
    type: Array,
    default: () => [],
  },
  menuSections: {
    type: Array,
    default: () => [],
  },
  thumbnailSize: {
    type: Number,
    default: 20,
  },
  roundedThumbnail: {
    type: Boolean,
    default: true,
  },
  showSearch: {
    type: Boolean,
    default: false,
  },
  tallSearch: { type: Boolean, default: false },
  searchPlaceholder: {
    type: String,
    default: '',
  },
  isSearching: {
    type: Boolean,
    default: false,
  },
  labelClass: {
    type: String,
    default: '',
  },
  disableLocalFiltering: {
    type: Boolean,
    default: false,
  },
  isLoading: {
    type: Boolean,
    default: false,
  },
  emptyStateMessage: {
    type: String,
    default: 'DROPDOWN_MENU.EMPTY_STATE',
  },
  compact: {
    type: Boolean,
    default: false,
  },
  // Optional form-picker behavior; action menus keep their existing defaults.
  portal: { type: Boolean, default: false },
  listbox: { type: Boolean, default: false },
  multiple: { type: Boolean, default: false },
  searchValue: { type: String, default: undefined },
  emptyState: { type: String, default: '' },
  scrollClass: { type: String, default: '' },
  showSectionDividers: { type: Boolean, default: true },
  autoFocus: { type: Boolean, default: true },
});

const emit = defineEmits(['action', 'search', 'empty']);
const compactActionMenu = inject('compactActionMenu', false);
const chatMenu = computed(() => props.chatMenu || compactActionMenu);

const { t } = useI18n();

const searchInput = ref(null);
const menuRef = ref(null);
const searchQuery = ref(props.searchValue ?? '');
watch(
  () => props.searchValue,
  value => {
    if (value !== undefined) searchQuery.value = value;
  }
);

watch(
  () => props.showSearch,
  isShown => {
    if (!isShown) searchQuery.value = '';
  }
);

const hasSections = computed(() => props.menuSections.length > 0);

const flattenedMenuItems = computed(() => {
  if (!hasSections.value) {
    return props.menuItems;
  }

  return props.menuSections.flatMap(section => section.items || []);
});

// Items that bring their own role (checkbox or radio options) form a menu.
const hasItemRoles = computed(() =>
  flattenedMenuItems.value.some(item => item.role)
);

const filteredMenuItems = computed(() => {
  if (props.disableLocalFiltering) return props.menuItems;
  if (!searchQuery.value) return flattenedMenuItems.value;

  return flattenedMenuItems.value.filter(item =>
    includesText(item.label, searchQuery.value)
  );
});

const filteredMenuSections = computed(() => {
  if (!hasSections.value) {
    return [];
  }

  if (props.disableLocalFiltering || !searchQuery.value) {
    return props.menuSections;
  }

  return props.menuSections
    .map(section => {
      const filteredItems = (section.items || []).filter(item =>
        includesText(item.label, searchQuery.value)
      );

      return {
        ...section,
        items: filteredItems,
      };
    })
    .filter(section => section.items.length > 0);
});

const handleSearchInput = event => {
  emit('search', event.target.value);

  const isEmpty = hasSections.value
    ? filteredMenuSections.value.length === 0
    : filteredMenuItems.value.length === 0;

  if (isEmpty) emit('empty');
};

const handleAction = item => {
  const { action, value, ...rest } = item;
  emit('action', { action, value, ...rest });
};

const handleItemKeydown = (event, item) => {
  if (!props.listbox || !['Enter', ' '].includes(event.key)) return;
  event.preventDefault();
  handleAction(item);
};

const shouldShowEmptyState = computed(() => {
  if (hasSections.value) {
    return filteredMenuSections.value.length === 0;
  }

  return filteredMenuItems.value.length === 0;
});

onMounted(() => {
  if (props.autoFocus && searchInput.value && props.showSearch) {
    searchInput.value.focus();
  }
});

defineExpose({
  focus: () =>
    (searchInput.value || menuRef.value)?.focus({ preventScroll: true }),
});
</script>

<template>
  <div
    ref="menuRef"
    :role="actionMenu ? 'menu' : undefined"
    :tabindex="listbox ? -1 : undefined"
    class="z-50 flex flex-col overflow-hidden [color-scheme:light] dark:[color-scheme:dark]"
    :class="[
      portal ? 'fixed' : 'absolute',
      chatMenu
        ? CHAT_ACTION_MENU_CLASS
        : [
            'bg-n-alpha-3 backdrop-blur-[100px] border-0 outline outline-1 outline-n-container min-w-[136px] shadow-lg px-0 pb-0',
            compact ? 'rounded-lg pt-1' : 'rounded-xl pt-2',
          ],
    ]"
  >
    <div
      v-if="showSearch"
      class="relative shrink-0"
      :class="
        chatMenu ? 'mb-1.5 w-0 min-w-full' : compact ? 'px-1 mb-1' : 'px-2 mb-2'
      "
    >
      <SearchInput
        ref="searchInput"
        v-model="searchQuery"
        :clear-on-escape="false"
        :tall="tallSearch"
        :placeholder="
          searchPlaceholder || t('DROPDOWN_MENU.SEARCH_PLACEHOLDER')
        "
        @input="handleSearchInput"
      >
        <template v-if="$slots['search-icon']" #icon>
          <slot name="search-icon" />
        </template>
      </SearchInput>
    </div>
    <OverlayScrollArea
      :role="listbox ? 'listbox' : hasItemRoles ? 'menu' : undefined"
      :aria-multiselectable="listbox ? multiple : undefined"
      :class="scrollClass"
      :content-class="[
        'flex flex-col',
        chatMenu
          ? 'gap-0 pe-3'
          : compact
            ? 'gap-0.5 ps-1 pe-3 pb-1'
            : 'gap-2 ps-2 pe-3 pb-2',
      ]"
    >
      <slot name="content">
        <template v-if="hasSections">
          <div
            v-for="(section, sectionIndex) in filteredMenuSections"
            :key="section.title || sectionIndex"
            :role="hasItemRoles && section.title ? 'group' : undefined"
            :aria-label="hasItemRoles ? section.title || undefined : undefined"
            class="flex flex-col"
            :class="chatMenu ? 'gap-0' : 'gap-1'"
          >
            <p
              v-if="section.title"
              :class="
                section.titleClass ||
                'px-2 py-2 text-xs mb-0 font-medium text-n-slate-11 uppercase tracking-wide sticky top-0 z-10 bg-n-alpha-3 backdrop-blur-sm truncate min-w-0'
              "
            >
              {{ section.title }}
            </p>
            <div
              v-if="section.isLoading"
              class="flex items-center justify-center py-2"
            >
              <Spinner :size="24" />
            </div>
            <div
              v-else-if="!section.items.length && section.emptyState"
              class="text-sm text-n-slate-11 px-2 py-1.5"
            >
              {{ section.emptyState }}
            </div>
            <MenuItem
              v-for="(item, itemIndex) in section.items"
              :key="item.value || itemIndex"
              :chat-menu="chatMenu"
              :compact="compact"
              :selected="item.isSelected"
              :action="item.action"
              :disabled="item.disabled"
              :title="item.title"
              :data-testid="item.testId"
              :role="
                item.role ||
                (listbox ? 'option' : actionMenu ? 'menuitem' : undefined)
              "
              :aria-checked="item.isChecked"
              :aria-selected="listbox ? Boolean(item.isSelected) : undefined"
              @click="handleAction(item)"
              @keydown="handleItemKeydown($event, item)"
            >
              <slot name="thumbnail" :item="item">
                <Avatar
                  v-if="item.thumbnail"
                  :name="item.thumbnail.name"
                  :src="item.thumbnail.src"
                  :size="thumbnailSize"
                  :rounded-full="item.thumbnail.roundedFull ?? roundedThumbnail"
                />
              </slot>
              <slot name="icon" :item="item">
                <TeamIcon v-if="item.team" :team="item.team" />
                <Icon
                  v-else-if="item.icon"
                  :icon="item.icon"
                  class="flex-shrink-0"
                  :class="
                    chatMenu ? 'size-[0.9375rem] text-n-slate-11' : 'size-3.5'
                  "
                />
              </slot>
              <EmojiIcon
                v-if="item.emoji"
                :value="item.emoji"
                :color="item.iconColor"
                class="flex-shrink-0 size-4"
              />
              <slot name="label" :item="item">
                <span
                  v-if="item.label"
                  class="min-w-0"
                  :class="[
                    chatMenu
                      ? 'whitespace-nowrap'
                      : 'text-sm font-420 whitespace-normal break-words',
                    labelClass,
                  ]"
                >
                  {{ item.label }}
                </span>
              </slot>
              <slot name="trailing-icon" :item="item" />
            </MenuItem>
            <div
              v-if="
                showSectionDividers &&
                sectionIndex < filteredMenuSections.length - 1
              "
              :class="
                chatMenu
                  ? CHAT_ACTION_MENU_SEPARATOR_CLASS
                  : 'h-px bg-n-alpha-2 mx-2 my-1'
              "
            />
          </div>
        </template>
        <template v-else>
          <div v-if="isLoading" class="flex items-center justify-center py-2">
            <Spinner :size="24" />
          </div>
          <MenuItem
            v-for="(item, index) in filteredMenuItems"
            :key="index"
            :chat-menu="chatMenu"
            :compact="compact"
            :selected="item.isSelected"
            :action="item.action"
            :disabled="item.disabled"
            :title="item.title"
            :data-testid="item.testId"
            :role="
              item.role ||
              (listbox ? 'option' : actionMenu ? 'menuitem' : undefined)
            "
            :aria-checked="item.isChecked"
            :aria-selected="listbox ? Boolean(item.isSelected) : undefined"
            @click="handleAction(item)"
            @keydown="handleItemKeydown($event, item)"
          >
            <slot name="thumbnail" :item="item">
              <Avatar
                v-if="item.thumbnail"
                :name="item.thumbnail.name"
                :src="item.thumbnail.src"
                :size="thumbnailSize"
                :rounded-full="item.thumbnail.roundedFull ?? roundedThumbnail"
              />
            </slot>
            <slot name="icon" :item="item">
              <TeamIcon v-if="item.team" :team="item.team" />
              <Icon
                v-else-if="item.icon"
                :icon="item.icon"
                class="flex-shrink-0"
                :class="
                  chatMenu ? 'size-[0.9375rem] text-n-slate-11' : 'size-3.5'
                "
              />
            </slot>
            <EmojiIcon
              v-if="item.emoji"
              :value="item.emoji"
              :color="item.iconColor"
              class="flex-shrink-0 size-4"
            />
            <slot name="label" :item="item">
              <span
                v-if="item.label"
                class="min-w-0"
                :class="[
                  chatMenu
                    ? 'whitespace-nowrap'
                    : 'text-sm font-420 whitespace-normal break-words',
                  labelClass,
                ]"
              >
                {{ item.label }}
              </span>
            </slot>
            <slot name="trailing-icon" :item="item" />
          </MenuItem>
        </template>
        <div
          v-if="shouldShowEmptyState"
          class="text-sm text-n-slate-11 px-2 py-1.5"
        >
          {{
            emptyState ||
            (isSearching
              ? t('DROPDOWN_MENU.SEARCHING')
              : searchQuery
                ? t('DROPDOWN_MENU.EMPTY_STATE')
                : t(emptyStateMessage))
          }}
        </div>
      </slot>
    </OverlayScrollArea>
    <div
      v-if="$slots.footer"
      class="shrink-0"
      :class="
        chatMenu
          ? '-mx-1.5 mt-1.5 px-1.5 pt-1.5 border-t border-[rgba(0,0,0,0.07)] dark:border-[rgba(255,255,255,0.1)]'
          : ''
      "
    >
      <slot name="footer" />
    </div>
  </div>
</template>
