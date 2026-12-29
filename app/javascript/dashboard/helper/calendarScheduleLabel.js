export const formatCalendarSchedule = (schedule, locale, t) => {
  const intervals = schedule.weekly_intervals || {};
  const days = [1, 2, 3, 4, 5, 6, 0];
  const groups = new Map();
  days.forEach(day => {
    let spans = intervals[String(day)] || [];
    if (!Object.keys(intervals).length && schedule.working_days.includes(day)) {
      spans = [[schedule.hour_start * 60, schedule.hour_end * 60]];
    }
    if (!spans.length) return;
    const key = JSON.stringify(spans);
    if (!groups.has(key)) groups.set(key, { days: [], spans });
    groups.get(key).days.push(day);
  });
  const dayLabel = day =>
    new Intl.DateTimeFormat(locale, {
      weekday: 'short',
      timeZone: 'UTC',
    })
      .format(new Date(Date.UTC(2030, 0, 13 + day)))
      .replace(/\.$/, '');
  const clock = minute =>
    `${String(Math.floor(minute / 60)).padStart(2, '0')}:${String(minute % 60).padStart(2, '0')}`;
  const list = labels =>
    new Intl.ListFormat(locale, { style: 'long', type: 'conjunction' }).format(
      labels
    );
  return [...groups.values()]
    .map(group => {
      const consecutive =
        group.days.length > 2 &&
        group.days.every(
          (day, index) =>
            !index ||
            days.indexOf(day) === days.indexOf(group.days[index - 1]) + 1
        );
      const labels = group.days.map(dayLabel);
      const dayText = consecutive
        ? t('CITAS_SIMPLE.RANGE', { start: labels[0], end: labels.at(-1) })
        : list(labels);
      const times = list(
        group.spans.map(([start, end]) =>
          t('CITAS_SIMPLE.RANGE', { start: clock(start), end: clock(end) })
        )
      );
      const text = `${dayText}, ${times}`;
      return text.charAt(0).toLocaleUpperCase(locale) + text.slice(1);
    })
    .join('; ');
};

export const summarizeCalendarSchedule = (schedule, locale, t) => {
  if (schedule.inherits_general) return t('CALENDAR_SETTINGS.GENERAL_HOURS');
  const intervals = schedule.weekly_intervals || {};
  const spans = Object.keys(intervals).length
    ? Object.values(intervals).filter(day => day.length)
    : schedule.working_days.map(() => [
        [schedule.hour_start * 60, schedule.hour_end * 60],
      ]);
  if (!spans.length) return t('APPOINTMENTS_SETUP.CLOSED_DAY');
  if (spans.some(day => JSON.stringify(day) !== JSON.stringify(spans[0])))
    return t('CALENDAR_SETTINGS.VARIABLE_HOURS');
  return formatCalendarSchedule(
    {
      ...schedule,
      weekly_intervals: Object.fromEntries(
        Object.entries(intervals).map(([day, times]) => [
          day,
          times.length ? [[times[0][0], times.at(-1)[1]]] : [],
        ])
      ),
    },
    locale,
    (key, values) =>
      key === 'CITAS_SIMPLE.RANGE' && /^\d{2}:/.test(values.start)
        ? `${values.start}–${values.end}`
        : t(key, values)
  );
};
