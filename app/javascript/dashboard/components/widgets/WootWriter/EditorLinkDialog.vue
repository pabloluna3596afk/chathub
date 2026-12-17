<script setup>
import { onMounted, ref, useId } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';

const emit = defineEmits(['submit', 'close']);
const { t } = useI18n();
const dialog = ref(null);
const href = ref('');
const invalidUrl = ref(false);
const titleId = useId();
onMounted(() => dialog.value.showModal());
const close = () => emit('close');
</script>

<template>
  <Teleport to="body">
    <dialog
      ref="dialog"
      :aria-labelledby="titleId"
      class="m-auto w-[calc(100%-2rem)] max-w-sm rounded-xl border border-n-weak bg-n-solid-2 p-4 text-n-slate-12 shadow-lg backdrop:bg-black/30"
      @cancel.prevent="close"
      @keydown.esc.stop.prevent="close"
      @mousedown="event => event.target === dialog && close()"
    >
      <form class="flex flex-col gap-3" @submit.prevent="emit('submit', href)">
        <h3 :id="titleId" class="m-0 text-heading-3">
          {{ t('CANNED_MGMT.EDITOR_LINK.TITLE') }}
        </h3>
        <label class="m-0 text-[0.8125rem] font-normal leading-4">
          {{ t('CANNED_MGMT.EDITOR_LINK.URL') }}
          <input
            v-model="href"
            type="url"
            required
            autofocus
            :placeholder="t('CANNED_MGMT.EDITOR_LINK.URL_PLACEHOLDER')"
            class="!mb-0 !mt-2 !text-[0.8125rem]"
            :aria-invalid="invalidUrl"
            @invalid.prevent="invalidUrl = true"
            @input="invalidUrl = false"
          />
        </label>
        <p v-if="invalidUrl" role="alert" class="m-0 text-xs text-n-ruby-11">
          {{ t('CANNED_MGMT.EDITOR_LINK.INVALID_URL') }}
        </p>
        <div class="flex justify-end gap-2">
          <Button
            type="button"
            intent="secondary"
            :label="t('CANNED_MGMT.EDITOR_LINK.CANCEL')"
            @click="close"
          />
          <Button
            type="submit"
            intent="primary"
            :label="t('CANNED_MGMT.EDITOR_LINK.SUBMIT')"
          />
        </div>
      </form>
    </dialog>
  </Teleport>
</template>
