import {
  taskDateGroup,
  taskDateParts,
  taskDateValue,
  taskIsOverdue,
  sortTasksForDay,
} from '../taskDates';

describe('task account dates', () => {
  const now = Date.parse('2026-12-28T02:00:00Z');
  const due = Date.parse('2026-12-28T04:00:00Z') / 1000;

  it('groups using the account day', () => {
    expect(taskDateGroup({ dueAt: due }, 'America/Guayaquil', now)).toBe(
      'today'
    );
    expect(taskDateGroup({ dueAt: due + 7200 }, 'America/Guayaquil', now)).toBe(
      'upcoming'
    );
    expect(taskDateGroup({}, 'America/Guayaquil', now)).toBe('no_date');
  });

  it('round trips account time and rejects a daylight saving gap', () => {
    expect(taskDateParts(due, 'America/Guayaquil')).toEqual({
      date: '2026-12-27',
      time: '23:00',
    });
    expect(
      new Date(
        taskDateValue('2026-12-27', '23:00', 'America/Guayaquil')
      ).toISOString()
    ).toBe('2026-12-28T04:00:00.000Z');
    expect(taskDateValue('2026-03-08', '02:30', 'America/New_York')).toBeNull();
    expect(taskDateValue('', '09:00', 'America/Guayaquil')).toBeNull();
  });

  it('does not mark completed work overdue and sorts undated work last', () => {
    expect(taskIsOverdue({ status: 'completed', dueAt: 1 }, now)).toBe(false);
    expect(taskIsOverdue({ status: 'blocked', dueAt: 1 }, now)).toBe(true);
    expect(
      sortTasksForDay(
        [{ id: 3 }, { id: 2, dueAt: due }, { id: 1, dueAt: 1 }],
        'America/Guayaquil',
        now
      ).map(task => task.id)
    ).toEqual([1, 2, 3]);
  });
});
