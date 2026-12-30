import { nextTick } from 'vue';

export const ROW_ACTIONS_CLASS =
  'opacity-0 group-hover/row:opacity-100 group-focus-within/row:opacity-100 has-[[aria-expanded=true]]:opacity-100 [&[open]]:opacity-100 [@media(hover:none)]:opacity-100';

export const closeRowMenu = async (event, toggle) => {
  const trigger = event.currentTarget.querySelector('button');
  toggle(false);
  await nextTick();
  trigger?.focus({ preventScroll: true });
};
