import {
  MODE,
  activationChoices,
  barPercent,
  defaultChoice,
  hasHiddenLabels,
  visibleLabels,
} from './labelSuggestions';

const row = (id, status, tenths = null) => ({
  label_id: id,
  title: `l${id}`,
  status,
  tenths,
});

describe('labelSuggestions helpers', () => {
  it('shows five labels and the rest only on request', () => {
    const labels = Array.from({ length: 8 }, (_, i) => row(i, 'studying'));
    expect(visibleLabels(labels)).toHaveLength(5);
    expect(visibleLabels(labels, true)).toHaveLength(8);
    expect(hasHiddenLabels(labels)).toBe(true);
    expect(hasHiddenLabels(labels.slice(0, 5))).toBe(false);
    expect(visibleLabels(undefined)).toEqual([]);
  });

  it('cannot choose "only ready" without a ready label', () => {
    const choices = activationChoices({
      overall_tenths: 7,
      labels: [row(1, 'studying', 6), row(2, 'few_examples')],
    });
    expect(choices.readyDisabled).toBe(true);
    expect(choices.wrongTenths).toBe(3);
  });

  it('names the ready labels and does not invent how often it is wrong', () => {
    const choices = activationChoices({
      overall_tenths: null,
      labels: [row(1, 'ready', 9), row(2, 'ready', 8), row(3, 'studying', 5)],
    });
    expect(choices.readyTitles).toEqual(['l1', 'l2']);
    expect(choices.readyDisabled).toBe(false);
    expect(choices.wrongTenths).toBeNull();
  });

  it('starts on the safest choice that can be picked, or on the current one', () => {
    const none = { readyDisabled: true };
    const some = { readyDisabled: false };
    expect(defaultChoice({ mode: MODE.OFF }, some)).toBe(MODE.READY);
    expect(defaultChoice({ mode: MODE.OFF }, none)).toBe(MODE.ALL);
    expect(defaultChoice({ mode: MODE.ALL }, some)).toBe(MODE.ALL);
  });

  it('draws nothing in the bar without a measurement', () => {
    expect(barPercent(null)).toBe(0);
    expect(barPercent(7)).toBe(70);
    expect(barPercent(12)).toBe(100);
  });
});
