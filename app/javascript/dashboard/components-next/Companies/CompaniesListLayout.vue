<script setup>
import CompanyHeader from './CompaniesHeader/CompanyHeader.vue';

defineProps({ headerTitle: { type: String, default: '' } });
const emit = defineEmits(['create']);
</script>

<template>
  <section class="flex h-full min-h-0 w-full flex-col bg-n-surface-1">
    <CompanyHeader :header-title="headerTitle" @create="emit('create')" />
    <main class="flex min-h-0 flex-1 flex-col px-6">
      <div class="mx-auto flex min-h-0 w-full max-w-5xl flex-1 flex-col py-4">
        <slot />
      </div>
    </main>
  </section>
</template>
