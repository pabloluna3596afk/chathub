<script setup>
defineProps({
  headerTitle: { type: String, required: true },
  headerDescription: { type: String, default: '' },
});
</script>

<template>
  <section
    class="flex flex-col gap-4 pt-6 pb-5 lg:flex-row lg:justify-between lg:items-start"
  >
    <div class="flex flex-col gap-2 min-w-0">
      <h1 class="text-heading-1 text-n-slate-12 break-words">
        {{ headerTitle }}
      </h1>
      <p
        v-if="headerDescription"
        class="text-body-main text-n-slate-11 mb-0 break-words"
      >
        {{ headerDescription }}
      </p>
    </div>
    <div class="flex flex-wrap items-center gap-2 lg:shrink-0">
      <slot />
    </div>
  </section>
</template>
