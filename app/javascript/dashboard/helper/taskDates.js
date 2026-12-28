import { formatInTimeZone } from 'date-fns-tz';
import { addDaysKey, todayKey, zonedDateTime } from './calendarTime';
import { OPEN_TASK_STATUSES } from './internalTaskUi';

export const TASK_DATE_GROUPS = ['overdue', 'today', 'upcoming', 'no_date'];
const TIME_UNITS = { minute: 60000, hour: 3600000, day: 86400000 };

export const taskIsOverdue = (task, now = Date.now()) =>
  Boolean(
    task.dueAt &&
      OPEN_TASK_STATUSES.includes(task.status) &&
      task.dueAt * 1000 < now
  );

export const taskDateGroup = (task, timezone, now = Date.now()) => {
  if (!task.dueAt) return 'no_date';
  if (task.dueAt * 1000 < now) return 'overdue';
  return todayKey(new Date(task.dueAt * 1000), timezone) ===
    todayKey(new Date(now), timezone)
    ? 'today'
    : 'upcoming';
};

export const sortTasksForDay = (tasks, timezone, now = Date.now()) =>
  [...tasks].sort((a, b) => {
    const difference =
      TASK_DATE_GROUPS.indexOf(taskDateGroup(a, timezone, now)) -
      TASK_DATE_GROUPS.indexOf(taskDateGroup(b, timezone, now));
    return (
      difference || (a.dueAt || Infinity) - (b.dueAt || Infinity) || a.id - b.id
    );
  });

export const taskDateParts = (value, timezone) => {
  if (!value) return { date: '', time: '09:00' };
  const instant =
    typeof value === 'number' ? new Date(value * 1000) : new Date(value);
  return {
    date: formatInTimeZone(instant, timezone, 'yyyy-MM-dd'),
    time: formatInTimeZone(instant, timezone, 'HH:mm'),
  };
};

export const taskDateValue = (date, time, timezone) => {
  if (!date) return null;
  const [hours, minutes] = time.split(':').map(Number);
  return zonedDateTime(date, hours, minutes, timezone);
};

export const taskDueLabel = (task, timezone, locale, t, now = Date.now()) => {
  if (!task.dueAt) return t('INTERNAL_TASKS.EDITOR.ADD_DATE');
  const date = new Date(task.dueAt * 1000);
  if (taskIsOverdue(task, now)) {
    const elapsed = task.dueAt * 1000 - now;
    let unit = 'day';
    if (Math.abs(elapsed) < TIME_UNITS.hour) unit = 'minute';
    else if (Math.abs(elapsed) < TIME_UNITS.day) unit = 'hour';
    const duration = TIME_UNITS[unit];
    return new Intl.RelativeTimeFormat(locale, { numeric: 'always' }).format(
      Math.min(-1, Math.round(elapsed / duration)),
      unit
    );
  }
  const time = new Intl.DateTimeFormat(locale, {
    timeZone: timezone,
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).format(date);
  const key = todayKey(date, timezone);
  if (key === todayKey(new Date(now), timezone)) return time;
  if (key === addDaysKey(todayKey(new Date(now), timezone), 1))
    return `${t('INTERNAL_TASKS.EDITOR.TOMORROW')}, ${time}`;
  return `${new Intl.DateTimeFormat(locale, { timeZone: timezone, day: 'numeric', month: 'short' }).format(date)}, ${time}`;
};
