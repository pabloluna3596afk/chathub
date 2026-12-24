import { getRandomColor, LABEL_COLORS } from '../labelColor';

const TINT = 0.16;
const LIGHT = [255, 255, 255];
const DARK = [28, 32, 36];

const luminance = rgb =>
  rgb
    .map(value => value / 255)
    .map(v => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4))
    .reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0);

const contrastOn = (hex, surface) => {
  const rgb = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16));
  const tint = rgb.map((v, i) => v * TINT + surface[i] * (1 - TINT));
  const [low, high] = [luminance(rgb), luminance(tint)].sort((a, b) => a - b);
  return (high + 0.05) / (low + 0.05);
};

describe('getRandomColor', () => {
  it('only offers colors from the readable palette', () => {
    Array.from({ length: 50 }).forEach(() =>
      expect(LABEL_COLORS).toContain(getRandomColor())
    );
  });

  it.each(LABEL_COLORS)('keeps %s readable on light and dark', color => {
    expect(contrastOn(color, LIGHT)).toBeGreaterThanOrEqual(3);
    expect(contrastOn(color, DARK)).toBeGreaterThanOrEqual(3);
  });
});
