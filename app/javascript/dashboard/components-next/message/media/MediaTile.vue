<script setup>
import { computed, shallowRef } from 'vue';
import { useI18n } from 'vue-i18n';
import { downloadFile } from '@chatwoot/utils';
import Button from 'next/button/Button.vue';
import Icon from 'next/icon/Icon.vue';
import { attachmentName, downloadAttachment } from './attachment';
import { useMediaState } from './useMediaState';
import { useMessageContext } from '../provider';

const props = defineProps({
  attachment: { type: Object, required: true },
  caption: { type: String, default: '' },
  index: { type: Number, required: true },
  total: { type: Number, required: true },
  more: { type: Number, default: 0 },
  channelType: { type: String, default: '' },
});
const emit = defineEmits(['open', 'error']);
const { t } = useI18n();
const { messageActions } = useMessageContext();
const single = computed(() => props.total === 1);
const isReel = computed(() => props.attachment.fileType === 'ig_reel');
const isVideo = computed(() =>
  ['video', 'ig_reel'].includes(props.attachment.fileType)
);
const dimensions = computed(() => ({
  width: props.attachment.width,
  height: props.attachment.height,
}));
const hasDimensions = computed(
  () => dimensions.value.width > 0 && dimensions.value.height > 0
);
const src = computed(() =>
  single.value && !isVideo.value
    ? props.attachment.dataUrl
    : props.attachment.thumbUrl || props.attachment.dataUrl
);
const alt = computed(
  () =>
    props.caption ||
    attachmentName(props.attachment) ||
    t('CONVERSATION.REPLY_PREVIEW.PHOTO')
);
const label = computed(() => {
  const position = { index: props.index + 1, total: props.total };
  return isVideo.value
    ? t('COMPONENTS.MEDIA.VIDEO_N_OF', position)
    : t('COMPONENTS.MEDIA.PHOTO_N_OF', position);
});
const { isLoaded, hasError, isExpired, errorText, onLoad, onError, retry } =
  useMediaState(
    () => props.attachment,
    () => props.channelType,
    src
  );
const videoDuration = shallowRef(0);
const durationLabel = computed(() => {
  const seconds = Math.floor(videoDuration.value);
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
});
const onMetadata = event => {
  const { duration } = event.target;
  videoDuration.value = Number.isFinite(duration) ? duration : 0;
};
const isDownloading = shallowRef(false);
const download = async () => {
  isDownloading.value = true;
  await downloadAttachment(props.attachment, downloadFile);
  isDownloading.value = false;
};
</script>

<template>
  <figure
    class="relative group overflow-hidden m-0"
    :class="[
      single
        ? hasDimensions
          ? 'rounded-[0.6875rem] w-fit max-w-[20rem]'
          : 'rounded-[0.6875rem] w-[20rem] max-w-full aspect-[4/3]'
        : 'h-full w-full min-w-0',
      {
        'min-w-40 min-h-40': single,
        'bg-n-alpha-1': hasError,
        'row-span-2': total === 3 && index === 0,
      },
    ]"
  >
    <!-- Keep the same frame while media loads, fails or retries. -->
    <svg
      v-if="single && hasDimensions"
      :viewBox="`0 0 ${dimensions.width} ${dimensions.height}`"
      :width="dimensions.width"
      :height="dimensions.height"
      aria-hidden="true"
      class="invisible w-auto h-auto max-h-[22rem] max-w-full"
    />
    <button
      v-if="!hasError"
      type="button"
      class="absolute inset-0 block size-full cursor-pointer overflow-hidden focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-n-brand"
      :aria-label="label"
      @click="emit('open', attachment)"
    >
      <span
        v-if="!isLoaded && !hasError"
        class="absolute inset-0 animate-pulse motion-reduce:animate-none bg-n-alpha-2"
        aria-hidden="true"
      />
      <video
        v-if="isVideo && !hasError && !attachment.thumbUrl"
        :src="attachment.dataUrl"
        class="absolute inset-0 size-full"
        :class="single ? 'object-contain' : 'object-cover'"
        muted
        playsinline
        preload="metadata"
        @loadedmetadata="onMetadata"
        @loadeddata="onLoad"
        @error="
          onError();
          emit('error');
        "
      />
      <img
        v-else-if="!hasError"
        :src="src"
        :alt="alt"
        :width="dimensions.width"
        :height="dimensions.height"
        loading="lazy"
        decoding="async"
        class="absolute inset-0 size-full transition-opacity duration-200 motion-reduce:transition-none"
        :class="[
          { 'opacity-0': !isLoaded },
          single ? 'object-scale-down' : 'object-cover',
        ]"
        @load="onLoad"
        @error="
          onError();
          emit('error');
        "
      />
      <span
        v-if="isReel"
        class="absolute bottom-2 start-2 rounded-full bg-n-black/60 p-1.5 text-white"
        aria-hidden="true"
      >
        <Icon icon="i-lucide-instagram" class="size-4" />
      </span>
      <span
        v-if="isVideo && !hasError"
        class="absolute inset-0 grid place-items-center"
      >
        <Icon
          icon="i-teenyicons-play-small-solid"
          class="size-12 p-2.5 rounded-full bg-n-black/60 text-white ring-1 ring-white/30 backdrop-blur-sm transition-transform group-hover:scale-105 motion-reduce:transform-none"
        />
      </span>
      <span
        v-if="isVideo && !isReel && videoDuration > 0"
        class="absolute bottom-2 start-2 rounded-full bg-n-black/60 px-2 py-0.5 text-xs tabular-nums text-white"
      >
        {{ durationLabel }}
      </span>
      <span
        v-if="more && !hasError"
        class="absolute inset-0 grid place-items-center bg-n-black/55 text-white text-xl font-semibold"
      >
        {{ t('COMPONENTS.MEDIA.MORE', { count: more }) }}
      </span>
    </button>
    <div
      v-if="hasError"
      v-overlay-scrollbar
      class="absolute inset-0 overflow-auto flex flex-col items-center gap-2 p-2 pb-10 text-center text-xs leading-4 text-n-slate-11"
      role="status"
    >
      <Icon
        icon="i-lucide-image-off"
        class="size-10 shrink-0 p-2.5 rounded-full bg-n-alpha-2 text-n-slate-11"
      />
      <span class="shrink-0">{{ errorText }}</span>
      <div v-if="!isExpired" class="flex shrink-0 flex-wrap gap-1">
        <Button
          size="xs"
          intent="secondary"
          :label="t('COMPONENTS.MEDIA.RETRY')"
          @click="retry"
        />
        <a
          :href="attachment.dataUrl"
          target="_blank"
          rel="noopener noreferrer"
          class="ui-link"
        >
          {{ t('COMPONENTS.MEDIA.OPEN_LINK') }}
        </a>
      </div>
    </div>
    <div
      v-else-if="single && !messageActions"
      class="absolute top-2 start-2 z-20 hidden [@media(min-width:768px)_and_(hover:hover)_and_(pointer:fine)]:flex opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 focus-within:opacity-100"
    >
      <Button
        size="xs"
        intent="tertiary"
        class="!size-6 !p-0 !rounded-md !bg-transparent flex items-center justify-center opacity-70 hover:opacity-100"
        icon="i-lucide-download"
        :aria-label="t('CONVERSATION.DOWNLOAD')"
        :is-loading="isDownloading"
        :disabled="isDownloading"
        @click="download"
      />
    </div>
  </figure>
</template>
