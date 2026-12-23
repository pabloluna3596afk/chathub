// Shared raised surfaces and counters, ready for other CRM controls.
export const CRM_RAISED_SURFACE =
  'bg-gradient-to-b from-white to-[#fbfbfd] shadow-[inset_0_1px_0_#fff,0_0_0_0.05rem_rgba(26,26,41,0.12),0_1px_2px_rgba(25,25,38,0.07)] dark:from-[#303031] dark:to-[#2a2a2b] dark:shadow-[inset_0_1px_0_#ffffff12,0_0_0_1px_#00000040,0_1px_2px_#0003]';

export const CRM_COUNTER_SURFACE =
  'inline-grid h-4 min-w-[1.125rem] shrink-0 place-items-center rounded px-1.5 text-[0.6875rem] leading-4 font-medium tabular-nums bg-black/[0.055] text-[#48484c] shadow-[inset_0_0_0_0.03125rem_rgba(0,0,0,0.06)] dark:bg-white/[0.06] dark:text-[#d6d6d9] dark:shadow-[inset_0_0_0_0.03125rem_#ffffff0e]';

export const CRM_CONTROL_HEIGHT = 'h-8 max-md:h-11 [@media(hover:none)]:h-11';
export const CRM_CONTROL_SQUARE =
  '!size-8 max-md:!size-11 [@media(hover:none)]:!size-11';

export const CRM_FORM_FIELD = `${CRM_RAISED_SURFACE} !h-8 !min-h-0 max-md:!h-11 [@media(hover:none)]:!h-11 !px-2.5 !py-1 !rounded-[0.4375rem] !text-[0.8125rem] !leading-4 placeholder:!text-n-slate-11 dark:placeholder:!text-n-slate-11 [&>span[class*='i-lucide-']]:!size-[0.9375rem]`;
