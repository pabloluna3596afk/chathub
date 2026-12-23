<script setup>
import { CRM_COUNTER_SURFACE } from 'dashboard/helper/crmSurface';
</script>

<template>
  <span
    :class="CRM_COUNTER_SURFACE"
    class="shrink-0 !h-4 !min-h-0 !py-0 !text-[0.625rem] !leading-4"
    data-beta-badge
  >
    {{ $t('GENERAL.BETA') }}
  </span>
</template>
