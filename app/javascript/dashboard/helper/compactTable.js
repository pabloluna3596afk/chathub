// The compact table of Contacts, shared so other lists look the same.
export const COMPACT_TABLE_SHELL =
  'relative z-0 flex min-h-0 w-full flex-1 flex-col overflow-auto rounded-xl border border-n-weak';
export const COMPACT_TABLE =
  'w-max min-w-full border-separate border-spacing-0';
export const COMPACT_TABLE_HEAD =
  'sticky top-0 border-b border-n-weak bg-n-surface-2 py-2 px-3 text-start text-xs font-semibold text-n-slate-11 uppercase tracking-wide select-none whitespace-nowrap';
export const COMPACT_TABLE_ROW =
  'group cursor-pointer transition-colors focus:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-n-brand';
export const COMPACT_TABLE_CELL = 'border-b border-n-weak py-1.5 px-3';
// Solid backgrounds only — sticky cells cannot use alpha or content shows through
export const compactCellBackground = selected =>
  selected
    ? 'bg-n-slate-3 dark:bg-n-solid-3 group-hover:bg-n-slate-4 dark:group-hover:bg-n-solid-3'
    : 'bg-n-surface-1 group-hover:bg-n-slate-2 dark:group-hover:bg-n-solid-2';
