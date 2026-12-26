<script setup>
import Button from 'dashboard/components-next/button/Button.vue';

defineProps({
  query: { type: String, default: '' },
  hasFilters: { type: Boolean, default: false },
});
defineEmits(['clear']);
</script>

<template>
  <div
    class="flex flex-col items-center px-4 py-14 text-center"
    data-testid="list-no-results"
  >
    <span
      aria-hidden="true"
      class="i-lucide-search mb-4 size-8 text-n-slate-10"
    />
    <p
      class="m-0 max-w-full break-words text-sm font-medium leading-5 text-n-slate-12"
    >
      {{
        query.trim()
          ? $t('LIST_TOOLBAR.NO_MATCH_QUERY', { query: query.trim() })
          : $t('LIST_TOOLBAR.NO_MATCH_FILTERS')
      }}
    </p>
    <p class="m-0 mt-1 text-ctl leading-5 text-n-slate-11">
      <template v-if="query.trim() && hasFilters">
        {{ $t('LIST_TOOLBAR.HINT_BOTH') }}
      </template>
      <template v-else-if="query.trim()">
        {{ $t('LIST_TOOLBAR.HINT_QUERY') }}
      </template>
      <template v-else>{{ $t('LIST_TOOLBAR.HINT_FILTERS') }}</template>
    </p>
    <Button
      class="mt-4"
      intent="secondary"
      size="sm"
      :label="$t('LIST_TOOLBAR.CLEAR_ALL')"
      @click="$emit('clear')"
    />
  </div>
</template>
