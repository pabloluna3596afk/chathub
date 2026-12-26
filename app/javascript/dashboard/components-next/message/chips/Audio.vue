<script setup>
import {
  computed,
  nextTick,
  onMounted,
  useTemplateRef,
  ref,
  watch,
  getCurrentInstance,
  watchEffect,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { useNow, usePreferredReducedMotion } from '@vueuse/core';
import Icon from 'next/icon/Icon.vue';
import CopilotFace from 'next/copilot/CopilotFace.vue';
import { timeStampAppendedURL } from 'dashboard/helper/URLHelper';
import { downloadFile } from '@chatwoot/utils';
import { useEmitter } from 'dashboard/composables/emitter';
import { emitter } from 'shared/helpers/mitt';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import ConversationAPI from 'dashboard/api/inbox/conversation';
import { useMessageContext } from '../provider.js';
import { useAutomaticAudio } from '../useAutomaticAudio';

const { attachment, showTranscribedText } = defineProps({
  attachment: {
    type: Object,
    required: true,
  },
  showTranscribedText: {
    type: Boolean,
    default: true,
  },
  compactControls: { type: Boolean, default: false },
});

const { conversationId } = useMessageContext();
const { t } = useI18n();
const selectedChat = useMapGetter('getSelectedChat');
const playerTooltip = content => ({
  content,
  popperClass: CHAT_ACTION_TOOLTIP_CLASS,
  placement: 'bottom',
});

defineOptions({
  inheritAttrs: false,
});

const timeStampURL = computed(() => {
  return timeStampAppendedURL(attachment.dataUrl);
});

// 32 px drawn; on touch screens only the invisible tap area grows (36 px wide, so neighbours do not overlap).
const AUDIO_TOOL_CLASS =
  "relative p-0 border-0 size-8 shrink-0 grid place-content-center disabled:cursor-not-allowed disabled:opacity-50 [@media(hover:none)]:before:absolute [@media(hover:none)]:before:content-[''] [@media(hover:none)]:before:-inset-x-0.5 [@media(hover:none)]:before:-inset-y-1";
const TRANSCRIPT_PREVIEW_LENGTH = 200;
// Up to a minute the text reads at a glance, so a summary adds nothing.
const TEXT_ONLY_SECONDS = 60;
const FACE_MOTION = {
  duration: 300,
  easing: 'cubic-bezier(0.645, 0.045, 0.355, 1)',
};
const transcribedText = ref(attachment.transcribedText || '');
const transcriptionQuota = ref(attachment.transcriptionQuota || {});
const audioReview = ref(attachment.audioReview || null);
const reviewQuota = ref(attachment.audioReviewQuota || {});
// The server does the work in the background. `requesting` covers the click until it answers and
// `requested` the work this agent started, whose end arrives with the updated message.
const requesting = ref('');
const requested = ref({});
const AUDIO_WORK_STALE_AFTER = 15 * 60 * 1000;
const now = useNow({ interval: 1000 });
const workOf = kind => {
  const work = attachment.audioWork?.[kind];
  const own = requested.value[kind];
  return own && work?.id !== own.id ? own : work;
};
const isProcessing = kind => {
  const work = workOf(kind);
  return (
    work?.status === 'processing' &&
    (!work.startedAt ||
      now.value.getTime() < work.startedAt * 1000 + AUDIO_WORK_STALE_AFTER)
  );
};
const isWorking = kind => requesting.value === kind || isProcessing(kind);
const isTranscribing = computed(
  () => !transcribedText.value && isWorking('transcription')
);
const isReviewing = computed(() => !audioReview.value && isWorking('review'));
const reviewError = ref('');
const showFullText = ref(false);
const canReview = computed(
  () =>
    reviewQuota.value.eligible &&
    selectedChat.value?.captain_state !== 'ai' &&
    !(
      selectedChat.value?.status === 'pending' &&
      selectedChat.value?.bot_handling
    )
);
const reviewLabels = computed(() => ({
  request: t('AUDIO_REVIEW.LABELS.REQUEST'),
  purpose: t('AUDIO_REVIEW.LABELS.PURPOSE'),
  missing: t('AUDIO_REVIEW.LABELS.MISSING'),
}));
const reviewLines = computed(() => audioReview.value?.lines || []);
const reviewDetails = computed(() =>
  reviewLines.value.filter(line => line.kind !== 'missing')
);
const reviewMissing = computed(() =>
  reviewLines.value.filter(line => line.kind === 'missing')
);
const currentTime = ref(0);
const duration = ref(0);
const isShort = computed(() => {
  const seconds = attachment.duration || duration.value;
  return seconds > 0 && seconds <= TEXT_ONLY_SECONDS;
});
// One action per audio: Copilot writes the short ones and also summarizes the long ones.
const showCopilotAction = computed(
  () =>
    canReview.value &&
    showTranscribedText &&
    // The result stays in the message, so it is asked for only once.
    !audioReview.value &&
    !(isShort.value && transcribedText.value) &&
    reviewQuota.value.reason !== 'account_disabled'
);
// Copilot already transcribes, so transcribing alone is offered only where Copilot does not apply.
const showTranscriptionAction = computed(
  () =>
    !canReview.value &&
    !transcribedText.value &&
    showTranscribedText &&
    transcriptionQuota.value.reason !== 'account_disabled'
);
// Only a result that lands while the agent watches eases in; saved ones are simply there.
const isFreshReview = ref(false);
const isFreshText = ref(false);
const reducedMotion = usePreferredReducedMotion();
const reviewPanel = useTemplateRef('reviewPanel');
const reviewFace = useTemplateRef('reviewFace');
// Starts the small face where the big one was, so it reads as one face moving to its place.
const shrinkFace = async () => {
  const from = reviewFace.value?.$el.getBoundingClientRect();
  const fromHeight = reviewPanel.value?.offsetHeight;
  await nextTick();
  const face = reviewFace.value?.$el;
  if (!from || !face?.animate) return;
  const to = face.getBoundingClientRect();
  if (!to.width) return;
  const shift = `translate(${from.left - to.left}px, ${from.top - to.top}px)`;
  face.animate(
    [
      {
        transformOrigin: '0 0',
        transform: `${shift} scale(${from.width / to.width})`,
      },
      { transformOrigin: '0 0', transform: 'none' },
    ],
    FACE_MOTION
  );
  // Only a summary of unusual length changes the height, and the chat follows it smoothly.
  const height = reviewPanel.value.offsetHeight;
  if (height !== fromHeight) {
    reviewPanel.value.animate(
      [{ height: `${fromHeight}px` }, { height: `${height}px` }],
      FACE_MOTION
    );
  }
};
watch(isReviewing, (working, wasWorking) => {
  if (!wasWorking || working) return;
  isFreshReview.value = !!audioReview.value;
  if (audioReview.value && reducedMotion.value !== 'reduce') shrinkFace();
});
const isTranscriptExpanded = ref(false);
const isTranscriptLong = computed(
  () => (transcribedText.value?.length || 0) > TRANSCRIPT_PREVIEW_LENGTH
);
const displayedTranscript = computed(() => {
  const text = transcribedText.value || '';
  if (!isTranscriptLong.value || isTranscriptExpanded.value) return text;
  return `${text.slice(0, TRANSCRIPT_PREVIEW_LENGTH).trimEnd()}…`;
});
watchEffect(() => {
  transcribedText.value = attachment.transcribedText || '';
  transcriptionQuota.value = attachment.transcriptionQuota || {};
  audioReview.value = attachment.audioReview || null;
  reviewQuota.value = attachment.audioReviewQuota || {};
});
const quotaTooltip = (quota, label) => {
  if (quota.reason === 'plan_unavailable') {
    return t('AUDIO_TRANSCRIPTION.PLAN_REQUIRED');
  }
  if (quota.reason === 'quota_insufficient') {
    return t('AUDIO_TRANSCRIPTION.INSUFFICIENT', {
      units: quota.units,
      remaining: quota.remaining,
    });
  }
  if (quota.reason === 'quota_exhausted') {
    return t('AUDIO_TRANSCRIPTION.QUOTA_EXHAUSTED');
  }
  return label;
};
const transcriptionTooltip = computed(() =>
  quotaTooltip(transcriptionQuota.value, t('AUDIO_TRANSCRIPTION.BUTTON'))
);
const copilotTooltip = computed(() =>
  quotaTooltip(
    reviewQuota.value,
    isShort.value ? t('AUDIO_REVIEW.TRANSCRIBE') : t('AUDIO_REVIEW.BUTTON')
  )
);
const showReviewFailure = quota => {
  if (!quota) {
    reviewError.value = t('AUDIO_REVIEW.ERROR');
    return;
  }
  reviewQuota.value = { ...reviewQuota.value, ...quota, available: false };
  useAlert(copilotTooltip.value);
};
const showTranscriptionFailure = quota => {
  if (!quota) {
    useAlert(t('AUDIO_TRANSCRIPTION.ERROR'));
    return;
  }
  transcriptionQuota.value = { ...quota, available: false };
  reviewQuota.value = { ...reviewQuota.value, ...quota, available: false };
  useAlert(transcriptionTooltip.value);
};
const request = async (
  kind,
  call,
  showResult,
  showFailure,
  { automatic } = {}
) => {
  const serverWork = attachment.audioWork;
  requesting.value = kind;
  try {
    const { data } = await call({
      conversationId: conversationId.value,
      attachmentId: attachment.id,
      ...(automatic && { automatic }),
    });
    if (data.status === 'processing') {
      const work = attachment.audioWork?.[kind];
      if (attachment.audioWork !== serverWork && work?.id !== data.request_id) {
        const hasResult =
          kind === 'review' ? audioReview.value : transcribedText.value;
        if (work?.status !== 'processing' && !hasResult)
          showFailure(work?.quota);
        return;
      }
      if (work?.id === data.request_id && work.status === 'failed') {
        showFailure(work.quota);
        return;
      }
      requested.value = {
        ...requested.value,
        [kind]: {
          id: data.request_id,
          status: 'processing',
          startedAt: data.started_at ?? Date.now() / 1000,
          automatic,
        },
      };
    } else {
      showResult(data);
    }
  } catch (error) {
    showFailure(error?.response?.data?.quota);
  } finally {
    requesting.value = '';
  }
};
const reviewAudio = async () => {
  if (isReviewing.value || isTranscribing.value || !canReview.value) return;
  if (!reviewQuota.value.available) return;
  reviewError.value = '';
  showFullText.value = false;
  await request(
    'review',
    params => ConversationAPI.reviewAudio(params),
    data => {
      audioReview.value = data.review;
      transcribedText.value = data.transcriptions;
    },
    showReviewFailure
  );
};
const transcribeAudio = async () => {
  if (
    isTranscribing.value ||
    isReviewing.value ||
    !transcriptionQuota.value.available
  )
    return;
  await request(
    'transcription',
    params => ConversationAPI.transcribeAudio(params),
    data => {
      transcribedText.value = data.transcriptions || '';
    },
    showTranscriptionFailure
  );
};
const askCopilot = () => (isShort.value ? transcribeAudio() : reviewAudio());
// Nobody asked for an automatic reading, so a failure stays quiet and leaves the button.
const isReadingAlone = ref(false);
const hasReadingFailed = ref(false);
const isAutomaticWork = computed(
  () =>
    isTranscribing.value &&
    (isReadingAlone.value || Boolean(workOf('transcription')?.automatic))
);
const player = useTemplateRef('player');
const { isPending: isAutomaticPending, holdBottom } = useAutomaticAudio({
  target: player,
  isAllowed: computed(
    () =>
      Boolean(attachment.audioAutomatic) &&
      showCopilotAction.value &&
      !hasReadingFailed.value &&
      !isTranscribing.value &&
      !isReviewing.value
  ),
  isWorking: isTranscribing,
  read: async () => {
    isReadingAlone.value = true;
    await request(
      'transcription',
      params => ConversationAPI.transcribeAudio(params),
      data => {
        transcribedText.value = data.transcriptions || '';
      },
      () => {
        hasReadingFailed.value = true;
      },
      { automatic: true }
    );
    isReadingAlone.value = false;
  },
});
// The text arrives together with the end of the work, so the watcher compares with the previous state.
watch(
  [transcribedText, isAutomaticWork],
  async ([text], [oldText, wasAlone]) => {
    if (!text || oldText || !wasAlone) return;
    isFreshText.value = true;
    const showBottom = holdBottom();
    await nextTick();
    showBottom?.(reducedMotion.value === 'reduce' ? 'auto' : 'smooth');
  }
);
const forget = kind => {
  const { [kind]: _, ...others } = requested.value;
  requested.value = others;
};
watch(
  () => attachment.audioWork,
  () => {
    requested.value = {};
  }
);
watch(
  [
    () => isProcessing('transcription'),
    () => isProcessing('review'),
    isAutomaticWork,
  ],
  (
    [transcription, review],
    [wasTranscribing, wasReviewing, wasAutomaticWork]
  ) => {
    if (wasTranscribing && !transcription && !transcribedText.value) {
      if (wasAutomaticWork) hasReadingFailed.value = true;
      else showTranscriptionFailure(workOf('transcription')?.quota);
      forget('transcription');
    }
    if (wasReviewing && !review && !audioReview.value) {
      showReviewFailure(workOf('review')?.quota);
      forget('review');
    }
  }
);

const audioPlayer = useTemplateRef('audioPlayer');

const isPlaying = ref(false);
const isMuted = ref(false);
const playbackTooltip = computed(() =>
  isPlaying.value ? t('AUDIO_PLAYER.PAUSE') : t('AUDIO_PLAYER.PLAY')
);
const volumeTooltip = computed(() =>
  isMuted.value ? t('AUDIO_PLAYER.UNMUTE') : t('AUDIO_PLAYER.MUTE')
);
const playbackSpeed = ref(1);
// While probing WebM/Opus duration we seek to a huge currentTime; ignore those
// timeupdates so the UI does not flash values like 150119987579016:31.
const isProbingDuration = ref(false);

const { uid } = getCurrentInstance();

const MAX_DISPLAY_SECONDS = 24 * 60 * 60; // 24h ceiling for mm:ss display

// MediaRecorder-produced WebM/Opus blobs lack a Duration header → <audio>.duration
// resolves to Infinity until we seek past the end, which forces the engine to
// scan the file and compute the real length. Safe no-op for files with a real
// duration already (mp3/m4a/etc).
const resolveStreamingDuration = () => {
  const el = audioPlayer.value;
  if (!el || isProbingDuration.value) return;

  isProbingDuration.value = true;
  const onProbeTimeUpdate = () => {
    el.removeEventListener('timeupdate', onProbeTimeUpdate);
    try {
      el.currentTime = 0;
    } catch {
      /* ignore */
    }
    const d = el.duration;
    if (Number.isFinite(d) && d > 0) {
      duration.value = d;
    }
    currentTime.value = 0;
    isProbingDuration.value = false;
  };

  el.addEventListener('timeupdate', onProbeTimeUpdate);
  try {
    el.currentTime = Number.MAX_SAFE_INTEGER;
  } catch {
    el.removeEventListener('timeupdate', onProbeTimeUpdate);
    isProbingDuration.value = false;
  }
};

const syncDurationFromElement = () => {
  const d = audioPlayer.value?.duration;
  if (!Number.isFinite(d) || d <= 0) {
    resolveStreamingDuration();
    return;
  }
  duration.value = d;
};

const onLoadedMetadata = () => {
  syncDurationFromElement();
};

const onDurationChange = () => {
  syncDurationFromElement();
};

const playbackSpeedLabel = computed(() => {
  return `${playbackSpeed.value}x`;
});

// There maybe a chance that the audioPlayer ref is not available
// When the onLoadMetadata is called, so we need to set the duration
// value when the component is mounted
onMounted(() => {
  syncDurationFromElement();
  audioPlayer.value.playbackRate = playbackSpeed.value;
});

watch(timeStampURL, (url, previousUrl) => {
  if (!url || url === previousUrl) return;

  const el = audioPlayer.value;
  if (!el) return;

  el.load();
  currentTime.value = 0;
  duration.value = 0;
  isPlaying.value = false;
  isProbingDuration.value = false;
});

// Listen for global audio play events and pause if it's not this audio
useEmitter('pause_playing_audio', currentPlayingId => {
  if (currentPlayingId !== uid && isPlaying.value) {
    try {
      audioPlayer.value.pause();
    } catch {
      /* ignore pause errors */
    }
    isPlaying.value = false;
  }
});

const formatTime = time => {
  if (time === null || time === undefined || Number.isNaN(time)) return '0:00';
  const seconds = Number(time);
  if (
    !Number.isFinite(seconds) ||
    seconds < 0 ||
    seconds > MAX_DISPLAY_SECONDS
  ) {
    return '0:00';
  }
  const minutes = Math.floor(seconds / 60);
  const secs = Math.floor(seconds % 60);
  return `${minutes}:${secs.toString().padStart(2, '0')}`;
};

const totalDurationLabel = computed(() => formatTime(duration.value));
const playbackTimeLabel = computed(() =>
  currentTime.value >= 1
    ? `${formatTime(currentTime.value)} / ${totalDurationLabel.value}`
    : totalDurationLabel.value
);

const toggleMute = () => {
  audioPlayer.value.muted = !audioPlayer.value.muted;
  isMuted.value = audioPlayer.value.muted;
};

const onTimeUpdate = () => {
  if (isProbingDuration.value) return;

  const currentPlaybackTime = audioPlayer.value?.currentTime;
  if (
    !Number.isFinite(currentPlaybackTime) ||
    currentPlaybackTime < 0 ||
    currentPlaybackTime > MAX_DISPLAY_SECONDS
  ) {
    return;
  }
  // Ignore probe overshoots if duration is already known
  if (duration.value > 0 && currentPlaybackTime > duration.value + 1) return;

  currentTime.value = currentPlaybackTime;
};

const seek = event => {
  const time = Number(event.target.value);
  if (!Number.isFinite(time) || time < 0) return;
  audioPlayer.value.currentTime = time;
  currentTime.value = time;
};

const playOrPause = () => {
  const el = audioPlayer.value;
  if (!el.paused) {
    el.pause();
    return;
  }

  emitter.emit('pause_playing_audio', uid);
  el.play().catch(() => {
    isPlaying.value = false;
  });
};

const onEnd = () => {
  isPlaying.value = false;
  currentTime.value = 0;
  playbackSpeed.value = 1;
  audioPlayer.value.playbackRate = 1;
};

const changePlaybackSpeed = () => {
  const speeds = [1, 1.5, 2];
  const currentIndex = speeds.indexOf(playbackSpeed.value);
  const nextIndex = (currentIndex + 1) % speeds.length;
  playbackSpeed.value = speeds[nextIndex];
  audioPlayer.value.playbackRate = playbackSpeed.value;
};

const downloadAudio = async () => {
  const { fileType, dataUrl, extension } = attachment;
  downloadFile({ url: dataUrl, type: fileType, extension });
};
</script>

<template>
  <audio
    ref="audioPlayer"
    controls
    class="hidden"
    playsinline
    @loadedmetadata="onLoadedMetadata"
    @durationchange="onDurationChange"
    @canplaythrough="onDurationChange"
    @timeupdate="onTimeUpdate"
    @play="isPlaying = true"
    @pause="isPlaying = false"
    @ended="onEnd"
  >
    <source :src="timeStampURL" />
  </audio>
  <div
    v-bind="$attrs"
    ref="player"
    class="rounded-xl w-full gap-2 p-1.5 bg-n-alpha-white flex flex-col items-center border border-n-container shadow-[0px_2px_8px_0px_rgba(94,94,94,0.06)]"
  >
    <div
      class="relative flex flex-wrap gap-1 w-full flex-1 items-center justify-start max-sm:gap-0.5"
    >
      <button
        v-tooltip="playerTooltip(playbackTooltip)"
        :aria-label="playbackTooltip"
        class="p-0 border-0 size-8 shrink-0"
        @click="playOrPause"
      >
        <Icon
          v-if="isPlaying"
          class="size-8"
          icon="i-teenyicons-pause-small-solid"
        />
        <Icon v-else class="size-8" icon="i-teenyicons-play-small-solid" />
      </button>
      <div class="tabular-nums text-xs whitespace-nowrap">
        {{ playbackTimeLabel }}
      </div>
      <div
        class="flex-1 min-w-8 items-center flex px-2 max-sm:min-w-6 max-sm:px-1"
      >
        <input
          type="range"
          :aria-label="t('AUDIO_PLAYER.SEEK')"
          min="0"
          :max="duration > 0 ? duration : 1"
          :value="currentTime"
          class="w-full h-1 bg-n-slate-12/40 rounded-lg appearance-none cursor-pointer accent-current"
          @input="seek"
        />
      </div>
      <button
        v-tooltip="
          playerTooltip(t('AUDIO_PLAYER.SPEED', { speed: playbackSpeedLabel }))
        "
        :aria-label="t('AUDIO_PLAYER.SPEED', { speed: playbackSpeedLabel })"
        class="border-0 w-10 h-6 shrink-0 grid place-content-center bg-n-alpha-2 hover:bg-alpha-3 rounded-2xl max-sm:w-8"
        @click="changePlaybackSpeed"
      >
        <span class="text-xs text-n-slate-11 font-medium">
          {{ playbackSpeedLabel }}
        </span>
      </button>
      <button
        v-if="!compactControls"
        v-tooltip="playerTooltip(volumeTooltip)"
        :aria-label="volumeTooltip"
        class="p-0 border-0 size-8 shrink-0 grid place-content-center max-sm:size-7"
        @click="toggleMute"
      >
        <Icon v-if="isMuted" class="size-4" icon="i-lucide-volume-off" />
        <Icon v-else class="size-4" icon="i-lucide-volume-2" />
      </button>
      <div
        v-if="showTranscriptionAction || showCopilotAction"
        data-audio-tools
        class="inline-flex shrink-0 items-center gap-1"
      >
        <button
          v-if="showTranscriptionAction"
          v-tooltip="playerTooltip(transcriptionTooltip)"
          type="button"
          class="rounded-md hover:enabled:bg-n-alpha-2"
          :class="AUDIO_TOOL_CLASS"
          :disabled="
            !transcriptionQuota.available || isTranscribing || isReviewing
          "
          :aria-label="transcriptionTooltip"
          @click="transcribeAudio"
        >
          <Icon
            class="size-3.5"
            :class="{ 'animate-spin': isTranscribing }"
            :icon="
              isTranscribing
                ? 'i-lucide-loader-circle'
                : 'i-material-symbols-speech-to-text'
            "
          />
        </button>
        <!-- Reading alone: a small face in the place of the button, nothing else moves. -->
        <span
          v-if="showCopilotAction && (isAutomaticPending || isAutomaticWork)"
          data-automatic-audio
          class="grid size-8 place-content-center text-n-blue-11 transition-opacity motion-reduce:transition-none"
          :class="{ 'opacity-0': !isAutomaticWork }"
        >
          <CopilotFace class="size-5" :listening="isAutomaticWork" />
        </span>
        <button
          v-else-if="showCopilotAction"
          v-tooltip="playerTooltip(copilotTooltip)"
          type="button"
          class="rounded-full text-n-blue-11 transition-transform hover:enabled:scale-110 motion-reduce:transition-none"
          :class="[
            AUDIO_TOOL_CLASS,
            // The face is listening below; its place here stays reserved.
            { 'pointer-events-none !opacity-0': isReviewing },
          ]"
          :disabled="isReviewing || isTranscribing || !reviewQuota.available"
          :aria-label="copilotTooltip"
          :aria-busy="isReviewing || isTranscribing"
          @click="askCopilot"
        >
          <CopilotFace class="size-6" :listening="isTranscribing" />
        </button>
      </div>
      <slot name="actions">
        <button
          v-tooltip="playerTooltip(t('CONVERSATION.DOWNLOAD'))"
          :aria-label="t('CONVERSATION.DOWNLOAD')"
          class="p-0 border-0 size-8 shrink-0 grid place-content-center max-sm:size-7"
          @click="downloadAudio"
        >
          <Icon class="size-4" icon="i-lucide-download" />
        </button>
      </slot>
      <slot name="reply-anchor" />
    </div>

    <p
      v-if="isTranscribing && !isAutomaticWork"
      role="status"
      class="m-0 w-full px-2 text-xs text-n-slate-11"
    >
      {{
        showCopilotAction
          ? t('AUDIO_REVIEW.LOADING')
          : t('AUDIO_TRANSCRIPTION.LOADING')
      }}
    </p>
    <div
      v-if="reviewError"
      role="alert"
      class="w-full px-2 text-xs text-n-ruby-11"
    >
      {{ reviewError }}
      <button
        type="button"
        class="ms-1 border-0 bg-transparent p-0 !text-xs font-medium [@media(pointer:coarse)]:min-h-11"
        @click="reviewAudio"
      >
        {{ t('AUDIO_REVIEW.RETRY') }}
      </button>
    </div>
    <section
      v-if="(audioReview || isReviewing) && showTranscribedText"
      ref="reviewPanel"
      class="w-full overflow-hidden rounded-lg bg-n-alpha-1 text-[0.8125rem] leading-[1.125rem] text-n-slate-12"
    >
      <!-- While listening, as tall as the usual summary so nothing jumps when it lands. -->
      <header
        class="flex items-center"
        :class="
          isReviewing
            ? 'h-[7.125rem] flex-col justify-center gap-2 px-2.5'
            : 'min-h-7 gap-1.5 px-2.5 pt-2 text-xs'
        "
      >
        <CopilotFace
          ref="reviewFace"
          class="shrink-0 text-n-blue-11"
          :class="isReviewing ? 'size-11' : 'size-4'"
          :listening="isReviewing"
        />
        <span
          class="min-w-0 truncate font-medium text-n-blue-11"
          :class="{ 'review-arrival review-title': isFreshReview }"
          :role="isReviewing ? 'status' : undefined"
        >
          {{
            isReviewing ? t('AUDIO_REVIEW.LOADING') : t('AUDIO_REVIEW.REVIEWED')
          }}
        </span>
        <button
          v-if="audioReview"
          type="button"
          class="ms-auto shrink-0 rounded-md border-0 bg-transparent px-1.5 py-0.5 !text-xs text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12"
          :class="{ 'review-arrival': isFreshReview }"
          @click="showFullText = !showFullText"
        >
          {{
            showFullText
              ? t('AUDIO_REVIEW.SHOW_REVIEW')
              : t('AUDIO_REVIEW.FULL_TEXT')
          }}
        </button>
      </header>
      <div v-if="audioReview" :class="{ 'review-arrival': isFreshReview }">
        <p v-if="showFullText" class="m-0 break-words px-2.5 pb-2.5 pt-1.5">
          {{ transcribedText }}
        </p>
        <template v-else>
          <dl
            v-if="reviewDetails.length"
            class="m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-2.5 gap-y-1 px-2.5 pb-2.5 pt-1.5"
          >
            <template v-for="(line, index) in reviewDetails" :key="index">
              <dt
                v-if="line.kind !== 'summary'"
                class="font-normal !leading-[1.125rem] text-n-slate-11"
              >
                {{ reviewLabels[line.kind] }}
              </dt>
              <dd
                class="m-0 min-w-0 break-words font-medium !leading-[1.125rem]"
                :class="{ 'col-span-2 font-normal': line.kind === 'summary' }"
              >
                {{ line.text }}
              </dd>
            </template>
          </dl>
          <dl
            v-for="(line, index) in reviewMissing"
            :key="index"
            class="m-0 flex items-start gap-1.5 bg-n-amber-3 px-2.5 py-1.5 text-n-amber-12 dark:text-n-amber-11"
          >
            <dt
              class="flex shrink-0 items-center gap-1.5 font-medium !leading-[1.125rem]"
            >
              <Icon
                icon="i-lucide-circle-alert"
                class="size-3.5"
                aria-hidden="true"
              />
              {{ reviewLabels.missing }}
            </dt>
            <dd class="m-0 min-w-0 break-words !leading-[1.125rem]">
              {{ line.text }}
            </dd>
          </dl>
        </template>
      </div>
    </section>

    <div
      v-else-if="transcribedText && showTranscribedText"
      class="text-n-slate-12 p-3 text-sm bg-n-alpha-1 rounded-lg w-full break-words"
      :class="{ 'review-arrival': isFreshText }"
    >
      {{ displayedTranscript }}
      <button
        v-if="isTranscriptLong"
        class="block mt-1 p-0 border-0 bg-transparent text-n-slate-11 hover:text-n-slate-12 font-medium"
        @click="isTranscriptExpanded = !isTranscriptExpanded"
      >
        {{
          isTranscriptExpanded
            ? $t('CONVERSATION.VOICE_CALL.TRANSCRIPT_SHOW_LESS')
            : $t('CONVERSATION.VOICE_CALL.TRANSCRIPT_SHOW_MORE')
        }}
      </button>
    </div>
  </div>
</template>

<style scoped>
@media (prefers-reduced-motion: no-preference) {
  .review-arrival {
    animation: review-arrival 260ms cubic-bezier(0.23, 1, 0.32, 1) 140ms
      backwards;
  }

  /* Waits for the face to clear its path. */
  .review-title {
    animation-delay: 240ms;
  }
}

@keyframes review-arrival {
  from {
    opacity: 0;
    transform: translateY(4px);
  }
}
</style>
