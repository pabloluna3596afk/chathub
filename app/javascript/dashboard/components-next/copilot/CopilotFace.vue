<script setup>
import { nextTick, useTemplateRef, watch } from 'vue';

// Same drawing as `i-woot-copilot` (theme/icons.js), split into parts so the face can move.
const props = defineProps({
  // Looks around, blinks and draws sound waves into the headphones.
  listening: { type: Boolean, default: false },
});

const face = useTemplateRef('face');
// The loop ends mid-gesture: ease the head and eyes back to rest instead of snapping.
watch(
  () => props.listening,
  async listening => {
    if (listening || !face.value?.animate) return;
    const poses = [
      ...face.value.querySelectorAll('.copilot-head, .copilot-gaze'),
    ].map(part => [part, getComputedStyle(part).transform]);
    await nextTick();
    poses.forEach(([part, transform]) => {
      if (!transform || transform === 'none') return;
      part.animate([{ transform }, { transform: 'none' }], {
        duration: 300,
        easing: 'ease-out',
      });
    });
  }
);
</script>

<template>
  <svg
    ref="face"
    viewBox="0 0 61 61"
    fill="currentColor"
    class="overflow-visible"
    :class="{ 'copilot-listening': listening }"
    aria-hidden="true"
  >
    <g transform="translate(-30.64 -24.6)">
      <template v-if="listening">
        <g
          v-for="side in ['left', 'right']"
          :key="side"
          :data-wave="side"
          :transform="side === 'right' ? 'translate(121.62 0) scale(-1 1)' : ''"
          fill="none"
          stroke="currentColor"
          stroke-width="2.8"
          stroke-linecap="round"
        >
          <path
            class="copilot-wave copilot-wave-near"
            d="m 26.4,51.6 q -3.2,5.2 0,10.4"
          />
          <path
            class="copilot-wave copilot-wave-far"
            d="m 21.8,48 q -5.4,8.8 0,17.6"
          />
        </g>
      </template>
      <g class="copilot-head">
        <path
          d="m 30.64,54.45 c 0,-3.41 2.88,-6.18 6.44,-6.18 h 1.61 v 15.39 c 0,0.89 -0.72,1.61 -1.61,1.61 -3.56,0 -6.44,-2.77 -6.44,-6.18 z"
        />
        <path
          d="m 84.64,53.27 c 0,-5.83 -2.63,-11.43 -7.32,-15.56 -4.69,-4.13 -11.05,-6.44 -17.68,-6.44 -6.63,0 -12.99,2.32 -17.68,6.44 -4.69,4.13 -7.32,9.72 -7.32,15.56 h 3.59 c 0,-5 2.26,-9.79 6.27,-13.32 4.01,-3.53 9.46,-5.52 15.14,-5.52 5.68,0 11.12,1.98 15.14,5.52 4.01,3.53 6.27,8.32 6.27,13.32 z"
        />
        <path
          d="m 83.22,49.18 c -2.86,0.74 -4.98,3.35 -4.98,6.44 v 4.99 c 0,3.1 2.11,5.7 4.98,6.45 h 2.78 c 2.86,-0.74 4.98,-3.35 4.98,-6.45 V 55.62 c 0,-3.1 -2.11,-5.7 -4.98,-6.44 z"
        />
        <g class="copilot-gaze">
          <path
            class="copilot-eye"
            d="m 47.89,52.74 c 0,-1.13 0.91,-2.04 2.04,-2.04 1.13,0 2.04,0.91 2.04,2.04 v 4.71 c 0,1.13 -0.91,2.04 -2.04,2.04 -1.13,0 -2.04,-0.91 -2.04,-2.04 z"
          />
          <path
            class="copilot-eye"
            d="m 54.42,52.74 c 0,-1.13 0.91,-2.04 2.04,-2.04 1.13,0 2.04,0.91 2.04,2.04 v 4.71 c 0,1.13 -0.91,2.04 -2.04,2.04 -1.13,0 -2.04,-0.91 -2.04,-2.04 z"
          />
        </g>
        <path
          fill-rule="evenodd"
          d="m 70.25,45.11 c -7.59,-1.07 -13.78,-1.11 -21.55,0 -1.96,0.28 -3.26,0.47 -4.25,0.76 -0.92,0.27 -1.44,0.59 -1.87,1.07 -0.89,1 -1.01,2.13 -1.13,6.07 -0.12,3.87 0.12,7.35 0.57,11.25 0.24,2.08 0.4,3.49 0.67,4.55 0.25,1.01 0.55,1.56 0.97,1.97 0.42,0.42 0.96,0.72 1.96,0.96 1.05,0.25 2.43,0.41 4.48,0.63 6.63,0.72 11.6,0.72 18.26,0 2.08,-0.22 3.48,-0.38 4.55,-0.63 1.01,-0.24 1.56,-0.53 1.98,-0.94 0.41,-0.4 0.72,-0.95 0.99,-2.01 0.28,-1.11 0.47,-2.58 0.75,-4.74 0.5,-3.85 0.85,-7.23 0.87,-10.93 0.01,-3.96 -0.07,-5.09 -0.97,-6.13 -0.44,-0.5 -0.97,-0.84 -1.91,-1.11 -1.01,-0.3 -2.35,-0.49 -4.36,-0.78 z m -22.02,-3.32 c 8.09,-1.16 14.59,-1.11 22.49,0 l 0.12,0.02 c 1.87,0.26 3.45,0.49 4.73,0.86 1.38,0.41 2.53,1.02 3.5,2.13 1.82,2.1 1.81,4.59 1.79,7.9 0,0.14 0,0.29 0,0.43 -0.01,3.92 -0.39,7.46 -0.89,11.35 l -0.01,0.1 c -0.26,2.03 -0.48,3.7 -0.81,5.03 -0.36,1.4 -0.89,2.6 -1.89,3.58 -1,0.98 -2.18,1.49 -3.55,1.81 -1.3,0.31 -2.91,0.48 -4.86,0.69 l -0.1,0.01 c -6.9,0.74 -12.1,0.75 -18.98,0 l -0.11,-0.01 c -1.92,-0.21 -3.52,-0.38 -4.8,-0.69 -1.37,-0.33 -2.54,-0.85 -3.53,-1.84 -1,-0.99 -1.52,-2.17 -1.86,-3.55 -0.32,-1.3 -0.51,-2.92 -0.73,-4.87 l -0.01,-0.11 c -0.46,-4.01 -0.71,-7.65 -0.59,-11.74 0,-0.15 0.01,-0.3 0.01,-0.44 0.1,-3.29 0.17,-5.75 1.97,-7.76 0.96,-1.07 2.09,-1.66 3.43,-2.05 1.25,-0.36 2.78,-0.58 4.61,-0.84 0.04,-0.01 0.07,-0.01 0.11,-0.02 z"
        />
        <path
          d="m 84.49,58.94 c 0,0 0.12,6.83 -1.28,11.83 -1.4,5 -5,6.4 -8.86,7.5 -3.86,1.1 -6.53,1 -6.53,1"
          fill="none"
          stroke="currentColor"
          stroke-width="3.2"
          stroke-linecap="round"
        />
      </g>
    </g>
  </svg>
</template>

<style scoped>
.copilot-wave {
  opacity: 0.55;
}

.copilot-head,
.copilot-eye {
  transform-box: fill-box;
  transform-origin: center;
}

@media (prefers-reduced-motion: no-preference) {
  .copilot-listening .copilot-head {
    animation: copilot-tilt 4.8s cubic-bezier(0.77, 0, 0.175, 1) infinite;
  }

  .copilot-listening .copilot-gaze {
    animation: copilot-gaze 4.8s cubic-bezier(0.77, 0, 0.175, 1) infinite;
  }

  .copilot-listening .copilot-eye {
    animation: copilot-blink 4.8s ease-out infinite;
  }

  /* The far wave leads, so the sound travels into the headphones. */
  .copilot-listening .copilot-wave {
    animation: copilot-wave 1.6s ease-in-out infinite both;
  }

  .copilot-listening .copilot-wave-near {
    animation-delay: 0.25s;
  }
}

/* The resting eyes sit left of centre, so looking right travels further. */
@keyframes copilot-gaze {
  0%,
  14%,
  92%,
  100% {
    transform: translateX(0);
  }
  22%,
  44% {
    transform: translateX(-2.4px);
  }
  54%,
  82% {
    transform: translateX(13px);
  }
}

@keyframes copilot-tilt {
  0%,
  14%,
  92%,
  100% {
    transform: rotate(0deg);
  }
  22%,
  44% {
    transform: rotate(-3deg);
  }
  54%,
  82% {
    transform: rotate(3deg);
  }
}

@keyframes copilot-blink {
  0%,
  7%,
  13%,
  64%,
  70%,
  100% {
    transform: scaleY(1);
  }
  10%,
  67% {
    transform: scaleY(0.12);
  }
}

@keyframes copilot-wave {
  0%,
  100% {
    opacity: 0;
    transform: translateX(-1.5px);
  }
  50% {
    opacity: 0.9;
    transform: translateX(1px);
  }
}
</style>
