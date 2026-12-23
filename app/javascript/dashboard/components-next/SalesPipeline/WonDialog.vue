<script setup>
import { onMounted, ref } from 'vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
const props = defineProps({
  amount: { type: [Number, String], default: '' },
  busy: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['confirm', 'close']);
const dialog = ref(null);
const value = ref(props.amount);
onMounted(() => dialog.value.open());
</script>

<template>
  <Dialog
    ref="dialog"
    :title="$t('SALES_PIPELINE.CONFIRM.win')"
    :confirm-button-label="$t('SALES_PIPELINE.CONFIRM_ACTION')"
    :disable-confirm-button="busy"
    :is-loading="busy"
    @close="emit('close')"
    @confirm="emit('confirm', { amount: value === '' ? null : Number(value) })"
  >
    <Input
      v-model="value"
      type="number"
      min="0"
      max="9999999.99"
      step="0.01"
      :label="$t('SALES_PIPELINE.AMOUNT')"
    />
    <p v-if="error" role="alert" class="text-n-ruby-11">{{ error }}</p>
  </Dialog>
</template>
