// Mid tones that stay readable as tinted text on both light and dark surfaces.
export const LABEL_COLORS = [
  '#E5484D',
  '#E54666',
  '#D6409F',
  '#B153C0',
  '#9D5BD2',
  '#7D66D9',
  '#5472E4',
  '#0083E8',
  '#068FB0',
  '#0C9484',
  '#299462',
  '#AB6400',
  '#E05A00',
  '#A18072',
];

export const getRandomColor = () =>
  LABEL_COLORS[Math.floor(Math.random() * LABEL_COLORS.length)];
