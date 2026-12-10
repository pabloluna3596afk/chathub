<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'next/icon/Icon.vue';
import Label from 'next/label/Label.vue';

defineProps({
  showText: { type: Boolean, default: true },
});

const { t } = useI18n();
const upgradeLabel = computed(() => t('SIDEBAR.UPGRADE'));
</script>

<template>
  <Label
    :label="showText ? upgradeLabel : ''"
    color="amber"
    compact
    :icon-only="!showText"
    data-testid="sidebar-upgrade-badge"
  >
    <template #icon>
      <span
        :title="showText ? undefined : upgradeLabel"
        :aria-label="showText ? undefined : upgradeLabel"
        :role="showText ? undefined : 'img'"
        :aria-hidden="showText ? 'true' : undefined"
        class="inline-grid size-3.5 place-items-center"
      >
        <Icon icon="i-lucide-crown" class="size-3.5" />
      </span>
    </template>
  </Label>
</template>
