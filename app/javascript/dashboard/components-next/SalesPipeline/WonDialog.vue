<script setup>
import { computed, onMounted, ref } from 'vue';
import { amountFromField, amountToField } from 'dashboard/helper/saleAmount';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
const props = defineProps({
  amount: { type: [Number, String], default: '' },
  busy: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits(['confirm', 'close']);
const dialog = ref(null);
const value = ref(amountToField(props.amount));
const parsed = computed(() => amountFromField(value.value));
const invalid = computed(() => parsed.value === undefined);
onMounted(() => dialog.value.open());
</script>

<template>
  <Dialog
    ref="dialog"
    :title="$t('SALES_PIPELINE.CONFIRM.win')"
    :confirm-button-label="$t('SALES_PIPELINE.CONFIRM_ACTION')"
    :disable-confirm-button="busy || invalid"
    :is-loading="busy"
    @close="emit('close')"
    @confirm="!invalid && emit('confirm', { amount: parsed })"
  >
    <Input
      v-model="value"
      inputmode="decimal"
      autocomplete="off"
      :label="$t('SALES_PIPELINE.AMOUNT')"
      :message="invalid ? $t('SALES_PIPELINE.AMOUNT_INVALID') : ''"
      :message-type="invalid ? 'error' : 'info'"
    />
    <p v-if="error" role="alert" class="text-n-ruby-11">{{ error }}</p>
  </Dialog>
</template>
