<script setup>
import { ref, computed, provide, nextTick, useId } from 'vue';
import { OnClickOutside } from '@vueuse/components';
import { useI18n } from 'vue-i18n';

import { showModal } from 'dashboard/helper/overlayFocus';
import Button from 'dashboard/components-next/button/Button.vue';
import OverlayScrollArea from 'dashboard/components-next/OverlayScrollArea.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

const props = defineProps({
  beforeClose: { type: Function, default: null },
  // A slot-only header must supply an accessible name.
  ariaLabel: { type: String, default: '' },
  ariaLabelledby: { type: String, default: '' },
  ariaDescribedby: { type: String, default: '' },
  type: {
    type: String,
    default: 'edit',
    validator: value => ['alert', 'edit'].includes(value),
  },
  title: {
    type: String,
    default: '',
  },
  description: {
    type: String,
    default: '',
  },
  cancelButtonLabel: {
    type: String,
    default: '',
  },
  confirmButtonLabel: {
    type: String,
    default: '',
  },
  disableConfirmButton: {
    type: Boolean,
    default: false,
  },
  isLoading: {
    type: Boolean,
    default: false,
  },
  showCancelButton: {
    type: Boolean,
    default: true,
  },
  showConfirmButton: {
    type: Boolean,
    default: true,
  },
  overflowYAuto: {
    type: Boolean,
    default: false,
  },
  // Title + footer stay put; only the default slot scrolls (ComboBox should teleport).
  bodyScroll: {
    type: Boolean,
    default: false,
  },
  compact: { type: Boolean, default: false },
  width: {
    type: String,
    default: 'lg',
    validator: value =>
      [
        'contacts',
        'sendCenter',
        'calendar',
        '3xl',
        '2xl',
        'xl',
        'lg',
        'md',
        'sm',
      ].includes(value),
  },
  position: {
    type: String,
    default: 'center',
    validator: value => ['center', 'top'].includes(value),
  },
});

const emit = defineEmits(['confirm', 'close']);

const { t } = useI18n();

const titleId = useId();
const descriptionId = useId();
const dialogRef = ref(null);
const dialogContentRef = ref(null);
const footerRef = ref(null);
const isOpen = ref(false);
const scrollBody = computed(() => props.bodyScroll || props.overflowYAuto);

// ComboBox menus teleport here so they stay in the dialog top-layer
// and are not clipped by the scrollable body.
provide('dialogPortalTarget', dialogRef);
// Forms that own their buttons teleport them here (see DialogFormFooter).
provide('dialogFooterTarget', footerRef);

// Explicit width: native <dialog> otherwise shrinks to content.
const widthClass = computed(() => {
  const classesMap = {
    contacts: 'w-[min(100vw-2rem,35rem)]',
    sendCenter: 'w-[calc(100vw-2rem)] max-w-[58rem]',
    calendar: 'w-[min(100vw-2rem,39rem)]',
    '5xl': 'w-[min(100vw-2rem,64rem)]',
    '3xl': 'w-[min(100vw-2rem,48rem)]',
    '2xl': 'w-[min(100vw-2rem,42rem)]',
    xl: 'w-[min(100vw-2rem,36rem)]',
    lg: 'w-[min(100vw-2rem,32rem)]',
    md: 'w-[min(100vw-2rem,28rem)]',
    sm: 'w-[min(100vw-2rem,24rem)]',
  };

  return classesMap[props.width] ?? classesMap.lg;
});

const positionClass = computed(() =>
  props.position === 'top' ? 'mt-[clamp(2rem,5dvh,5rem)] mb-auto' : ''
);

const dialogOverflowClass = computed(() => {
  // Keep overflow visible so teleported ComboBox menus aren't clipped by <dialog>.
  if (scrollBody.value) return 'max-h-[90dvh] overflow-visible';
  return 'overflow-visible';
});

const formClass = computed(() => {
  const spacing = props.compact ? 'gap-3.5 p-3.5' : 'gap-6 p-6';
  // Avoid `transform` with bodyScroll so fixed teleported menus aren't trapped.
  if (scrollBody.value) {
    const scrollSpacing = props.compact
      ? 'gap-3.5 p-3.5 pb-[max(0.875rem,env(safe-area-inset-bottom))] md:pb-3.5'
      : 'gap-4 p-6 pb-[max(1.5rem,env(safe-area-inset-bottom))] md:pb-6';
    return `flex flex-col w-full max-h-[90dvh] ${scrollSpacing} overflow-hidden text-start align-middle transition-all duration-300 ease-in-out bg-n-alpha-3 backdrop-blur-[100px] shadow-xl rounded-xl`;
  }
  return `flex flex-col w-full h-auto ${spacing} overflow-visible text-start align-middle transition-all duration-300 ease-in-out transform bg-n-alpha-3 backdrop-blur-[100px] shadow-xl rounded-xl`;
});

const open = async () => {
  if (isOpen.value) return;
  isOpen.value = true;
  // Mount the fields before the browser chooses the initial focus target.
  await nextTick();
  if (isOpen.value) showModal(dialogRef.value);
};

const close = () => {
  if (!isOpen.value) return;
  isOpen.value = false;
  dialogRef.value?.close();
  emit('close');
};

const dismiss = async () => {
  if (props.isLoading) return;
  if (props.beforeClose && !(await props.beforeClose())) return;
  close();
};

// Only close if the close event originated from this dialog,
// not from a child dialog (e.g. ProseMirror prompt) bubbling up.
const handleDialogClose = e =>
  e.target === dialogRef.value && !dialogRef.value.open && close();

// Only close on click-outside if this dialog is the topmost one.
// Ignore teleported field menus (siblings of the form, still in <dialog>).
const handleClickOutside = event => {
  if (props.isLoading) return;
  if (
    event?.target?.closest?.(
      '[data-combobox-dropdown], [data-menu-popover], [data-floating-panel]'
    )
  )
    return;
  const dialogs = document.querySelectorAll('dialog[open]');
  if (dialogs[dialogs.length - 1] === dialogRef.value) dismiss();
};

const confirm = () => {
  if (props.isLoading || props.disableConfirmButton) return;
  emit('confirm');
};

defineExpose({ open, close });
</script>

<template>
  <TeleportWithDirection to="body">
    <dialog
      ref="dialogRef"
      class="transition-all duration-300 ease-in-out shadow-xl rounded-xl [color-scheme:light] dark:[color-scheme:dark] [&:has([data-floating-panel]:popover-open)]:!overflow-hidden [&:has([data-floating-panel]:popover-open)_[data-dialog-scroll-body]>[data-overlay-scroll-content]]:!overflow-hidden"
      :class="[widthClass, positionClass, dialogOverflowClass]"
      :aria-labelledby="ariaLabelledby || (title ? titleId : undefined)"
      :aria-label="title ? undefined : ariaLabel || undefined"
      :aria-describedby="
        ariaDescribedby ||
        (description || $slots.description ? descriptionId : undefined)
      "
      tabindex="-1"
      @close.prevent="handleDialogClose"
      @cancel.prevent="$event.target === dialogRef && dismiss()"
    >
      <!-- Field portals stay outside the conditional form's DOM anchors. -->
      <div class="contents">
        <OnClickOutside v-if="isOpen" @trigger="handleClickOutside">
          <form
            ref="dialogContentRef"
            class="relative"
            :class="formClass"
            @submit.prevent="confirm"
            @click.stop
          >
            <div
              v-if="title || description || $slots.description"
              class="flex flex-col gap-2 shrink-0"
            >
              <h3
                v-if="title"
                :id="titleId"
                class="text-base font-medium leading-6 text-n-slate-12"
              >
                {{ title }}
              </h3>
              <div v-if="description || $slots.description" :id="descriptionId">
                <slot name="description">
                  <p v-if="description" class="mb-0 text-sm text-n-slate-11">
                    {{ description }}
                  </p>
                </slot>
              </div>
            </div>
            <!-- Explicit max-height so the scrollbar appears when fields overflow -->
            <OverlayScrollArea
              v-if="isOpen && scrollBody"
              data-dialog-scroll-body
              class="-mx-3.5 max-h-[calc(90dvh-11rem)]"
              :class="{ '-my-0.5': compact }"
              :content-class="compact ? 'px-3.5 py-0.5' : 'px-3.5'"
            >
              <slot />
            </OverlayScrollArea>
            <slot v-else-if="isOpen" />
            <div
              ref="footerRef"
              class="shrink-0 empty:hidden"
              :class="{ 'pt-4 border-t border-n-weak': scrollBody && !compact }"
            >
              <slot name="footer">
                <div
                  v-if="showCancelButton || showConfirmButton"
                  class="flex items-center justify-end w-full gap-2 max-md:gap-3"
                >
                  <Button
                    v-if="showCancelButton"
                    variant="faded"
                    color="slate"
                    :label="cancelButtonLabel || t('DIALOG.BUTTONS.CANCEL')"
                    :class="{ 'max-md:flex-1 max-md:min-h-ctl-lg': !compact }"
                    type="button"
                    :disabled="isLoading"
                    @click="dismiss"
                  />
                  <Button
                    v-if="showConfirmButton"
                    :color="type === 'edit' ? 'blue' : 'ruby'"
                    :label="confirmButtonLabel || t('DIALOG.BUTTONS.CONFIRM')"
                    :class="{ 'max-md:flex-1 max-md:min-h-ctl-lg': !compact }"
                    :is-loading="isLoading"
                    :disabled="disableConfirmButton || isLoading"
                    type="submit"
                  />
                </div>
              </slot>
            </div>
          </form>
        </OnClickOutside>
      </div>
    </dialog>
  </TeleportWithDirection>
</template>

<style scoped>
dialog::backdrop {
  @apply bg-n-alpha-black1 backdrop-blur-[4px];
}
</style>
