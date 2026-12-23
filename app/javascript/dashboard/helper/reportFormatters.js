const DURATION_UNITS = [
  { seconds: 86400, unit: 'day' },
  { seconds: 3600, unit: 'hour' },
  { seconds: 60, unit: 'minute' },
  { seconds: 1, unit: 'second' },
];

export const formatReportDuration = (seconds, locale) => {
  const index = DURATION_UNITS.findIndex(unit => seconds >= unit.seconds);
  const firstIndex = index === -1 ? DURATION_UNITS.length - 1 : index;
  const units = DURATION_UNITS.slice(firstIndex, firstIndex + 2);
  let remainder = seconds;
  return units
    .map(({ seconds: size, unit }, position) => {
      const value = Math.floor(remainder / size);
      remainder %= size;
      if (!value && position > 0) return '';
      return new Intl.NumberFormat(locale.replace('_', '-'), {
        style: 'unit',
        unit,
        unitDisplay: 'short',
      }).format(value);
    })
    .filter(Boolean)
    .join(' ');
};

export const formatReportDate = (date, period, locale) => {
  const language = locale.replace('_', '-');
  const options = {
    day: { day: '2-digit', month: 'short' },
    month: { month: 'short', year: 'numeric' },
    year: { year: 'numeric' },
  };
  if (period === 'week') {
    const first = new Date(date);
    first.setDate(first.getDate() - first.getDay());
    const last = new Date(first);
    last.setDate(last.getDate() + 6);
    const formatter = new Intl.DateTimeFormat(language, options.day);
    return `${formatter.format(first)} - ${formatter.format(last)}`;
  }
  return new Intl.DateTimeFormat(
    language,
    options[period] || options.day
  ).format(date);
};
