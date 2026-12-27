// Pure helpers for the "Suggest labels" (Experimental) section. The server decides every state (ready, studying,
// active); these only prepare what the section and its dialog show.

export const MODE = Object.freeze({ OFF: 'off', READY: 'ready', ALL: 'all' });

const SHOWN = 5;

// Five labels, and the rest behind "see all".
export const visibleLabels = (labels = [], showAll = false) =>
  showAll ? labels : labels.slice(0, SHOWN);

export const hasHiddenLabels = (labels = []) => labels.length > SHOWN;

// What the activation dialog offers. "Only ready" cannot be chosen without a ready label; "all" says how often it is
// wrong today, or that it is not known yet (nothing is invented).
export const activationChoices = panel => {
  const labels = panel?.labels || [];
  const ready = labels.filter(label => label.status === 'ready');
  const tenths = panel?.overall_tenths;
  return {
    readyTitles: ready.map(label => label.title),
    readyDisabled: ready.length === 0,
    wrongTenths: tenths === null || tenths === undefined ? null : 10 - tenths,
  };
};

// The mode that starts selected: the current one if it is on, otherwise the safest one that can be chosen.
export const defaultChoice = (panel, choices) => {
  if (panel?.mode && panel.mode !== MODE.OFF) return panel.mode;
  return choices.readyDisabled ? MODE.ALL : MODE.READY;
};

// Bar fill and goal mark, as percentages of the bar (10 of every 10 is the full bar).
export const barPercent = tenths =>
  tenths === null || tenths === undefined
    ? 0
    : Math.max(0, Math.min(100, tenths * 10));
