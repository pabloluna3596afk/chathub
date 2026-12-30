// Pure helpers for the "Support tasks" screen.

export const LOW_AT = 80;

// How much of the internal-actions bag is used, and what to tell about it.
// mode comes from the usage API (included, unlimited, not_included).
export const bagState = ({ limits, mode = 'included' }) => {
  if (mode === 'unlimited') return { kind: 'unlimited', percent: 0 };
  if (mode === 'not_included') return { kind: 'not_included', percent: 0 };
  // "Not included" only comes from the server's bag mode. Missing limits (still loading) or a spent
  // figure without a total say nothing about the plan.
  if (!limits) return { kind: 'unknown', percent: 0 };
  const total = Number(limits.totalCount) || 0;
  const used = Number(limits.consumed) || 0;
  if (total <= 0) {
    return limits.consumed == null
      ? { kind: 'unknown', percent: 0 }
      : { kind: 'used_only', percent: 0, used };
  }
  const percent = Math.min(100, (used / total) * 100);
  let kind = 'ok';
  if (limits.currentAvailable === 0) kind = 'out';
  else if (used < total && percent >= LOW_AT) kind = 'low';
  return { kind, percent, used, total };
};

const spent = row => Number(row.units) || 0;

// The three lists of the screen. Free tasks never show; the unclassified ones
// only show when they spent, so the rows still add up to the bag.
export const groupSupportTasks = rows => {
  const visible = (rows || []).filter(row => row.mode !== 'hidden');
  const byUse = list => [...list].sort((a, b) => spent(b) - spent(a));
  return {
    auto: byUse(visible.filter(row => row.mode === 'auto')),
    onRequest: byUse(visible.filter(row => row.mode === 'on_request')),
    other: byUse(visible.filter(row => row.mode === 'other' && spent(row) > 0)),
  };
};

// Where the control of a task lives.
export const CONTROL = Object.freeze({
  AUDIO_MODE: 'audio_mode',
  ASSISTANT_SETTINGS: 'assistant_settings',
  INTEGRATION: 'integration',
});
