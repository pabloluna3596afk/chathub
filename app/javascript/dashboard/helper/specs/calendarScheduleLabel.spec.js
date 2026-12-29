import {
  formatCalendarSchedule,
  summarizeCalendarSchedule,
} from '../calendarScheduleLabel';

const t = (_, { start, end }) => `${start} a ${end}`;
const format = weekly_intervals =>
  formatCalendarSchedule({ working_days: [], weekly_intervals }, 'es', t);
const hours = [
  [480, 780],
  [840, 1080],
];

it('joins consecutive weekdays and split hours', () => {
  expect(
    format(Object.fromEntries([1, 2, 3, 4, 5].map(day => [day, hours])))
  ).toBe('Lun a vie, 08:00 a 13:00 y 14:00 a 18:00');
});
it('lists separate days', () => {
  expect(format({ 1: hours, 3: hours, 5: hours })).toBe(
    'Lun, mié y vie, 08:00 a 13:00 y 14:00 a 18:00'
  );
});
it('shows a single day', () => {
  expect(format({ 2: [[540, 720]] })).toBe('Mar, 09:00 a 12:00');
});
it('keeps different schedules separate', () => {
  expect(format({ 1: [[480, 780]], 2: [[540, 720]], 3: [[480, 780]] })).toBe(
    'Lun y mié, 08:00 a 13:00; Mar, 09:00 a 12:00'
  );
});
it('formats legacy working days and empty schedules', () => {
  expect(
    formatCalendarSchedule(
      { working_days: [1], hour_start: 8, hour_end: 18 },
      'es',
      t
    )
  ).toBe('Lun, 08:00 a 18:00');
  expect(format({})).toBe('');
});

it('summarizes the working span while preserving breaks in the detail', () => {
  const schedule = {
    working_days: [],
    weekly_intervals: Object.fromEntries(
      [1, 2, 3, 4, 5].map(day => [day, hours])
    ),
  };
  expect(summarizeCalendarSchedule(schedule, 'es', t)).toBe(
    'Lun a vie, 08:00–18:00'
  );
  expect(formatCalendarSchedule(schedule, 'es', t)).toContain('13:00 y 14:00');
});

it('identifies inherited, variable and closed schedules', () => {
  const translate = key => key;
  expect(
    summarizeCalendarSchedule({ inherits_general: true }, 'en', translate)
  ).toBe('CALENDAR_SETTINGS.GENERAL_HOURS');
  expect(
    summarizeCalendarSchedule(
      { weekly_intervals: { 1: hours, 2: [[540, 720]] } },
      'en',
      translate
    )
  ).toBe('CALENDAR_SETTINGS.VARIABLE_HOURS');
  expect(summarizeCalendarSchedule({ working_days: [] }, 'en', translate)).toBe(
    'APPOINTMENTS_SETUP.CLOSED_DAY'
  );
});
