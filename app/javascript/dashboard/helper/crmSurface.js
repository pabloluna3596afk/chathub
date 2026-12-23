// Shared raised surfaces and counters. The values live in the UI tokens
// (_next-colors.scss + tailwind.config.js), so they switch with the theme.
export const CRM_RAISED_SURFACE = 'bg-ctl-raised shadow-ctl-raised';

export const CRM_COUNTER_SURFACE =
  'inline-grid h-4 min-w-[1.125rem] shrink-0 place-items-center rounded px-1.5 text-[0.6875rem] leading-4 font-medium tabular-nums bg-n-counter text-n-counter-text shadow-ctl-counter';

export const CRM_CONTROL_HEIGHT =
  'h-ctl max-md:h-ctl-touch [@media(hover:none)]:h-ctl-touch';
export const CRM_CONTROL_SQUARE =
  '!size-ctl max-md:!size-ctl-touch [@media(hover:none)]:!size-ctl-touch';
