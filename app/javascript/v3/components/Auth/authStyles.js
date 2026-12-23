// Component tokens layered over the dashboard's light/dark semantic palette.
export const AUTH_FIELD_CLASS =
  'reset-base m-0 block min-h-14 w-full min-w-0 rounded-xl border border-solid border-n-slate-9 dark:border-n-slate-10 bg-n-solid-1 px-4 py-3 text-base leading-6 text-n-slate-12 outline-none placeholder:text-n-slate-11 hover:border-n-slate-11 focus-visible:border-n-brand dark:focus-visible:border-n-brand focus-visible:ring-2 focus-visible:ring-n-brand/30 disabled:cursor-not-allowed disabled:opacity-60 dark:bg-n-solid-3 motion-safe:transition-colors motion-safe:duration-150';

// ComboBox's shared Button has its own size, border and outline utilities.
export const AUTH_SELECT_TRIGGER_CLASS =
  '!h-14 !rounded-xl !border !border-solid !border-n-slate-9 dark:!border-n-slate-10 !bg-n-solid-1 dark:!bg-n-solid-3 !px-4 !py-3 !text-base !font-normal !leading-6 !text-n-slate-12 !outline-none hover:enabled:!border-n-slate-11 focus-visible:!border-n-brand dark:focus-visible:!border-n-brand focus-visible:ring-2 focus-visible:ring-n-brand/30 motion-reduce:transition-none';

export const AUTH_LABEL_CLASS = 'text-sm font-medium leading-5 text-n-slate-12';

const AUTH_LINK_BASE =
  'inline-flex items-center justify-center gap-2 rounded-lg font-medium text-n-slate-12 underline decoration-n-slate-7 underline-offset-4 hover:decoration-current focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-brand disabled:cursor-not-allowed disabled:opacity-60 aria-disabled:cursor-not-allowed aria-disabled:opacity-60 motion-safe:transition-colors motion-safe:duration-150 motion-reduce:[&_svg]:animate-none';

export const AUTH_LINK_CLASS = `${AUTH_LINK_BASE} min-h-11 text-sm leading-5`;

// Compact steps: 32 px everywhere; on touch screens an invisible 40 px layer widens the tap area.
export const AUTH_TOUCH_AREA =
  "[@media(hover:none)]:relative [@media(hover:none)]:before:absolute [@media(hover:none)]:before:content-[''] [@media(hover:none)]:before:left-1/2 [@media(hover:none)]:before:top-1/2 [@media(hover:none)]:before:-translate-x-1/2 [@media(hover:none)]:before:-translate-y-1/2 [@media(hover:none)]:before:[width:max(100%,2.5rem)] [@media(hover:none)]:before:[height:max(100%,2.5rem)]";

export const AUTH_COMPACT_LABEL_CLASS =
  'text-ctl font-normal text-crm-menu-strong dark:text-crm-menu-strong-dark';

export const AUTH_COMPACT_LINK_CLASS = `${AUTH_LINK_BASE} ${AUTH_TOUCH_AREA} h-ctl text-ctl font-normal`;

export const AUTH_COMPACT_TEXTAREA_CLASS =
  'reset-base block min-h-20 w-full resize-y rounded-ctl border-0 bg-ctl-raised px-3 py-2 text-ctl text-n-ink shadow-ctl-raised outline outline-1 outline-offset-[-1px] outline-transparent placeholder:text-n-ink-3 focus-visible:outline-n-brand disabled:cursor-not-allowed disabled:opacity-50';
