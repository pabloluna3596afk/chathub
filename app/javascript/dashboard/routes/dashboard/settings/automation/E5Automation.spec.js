import { describe, expect, it } from 'vitest';
import {
  AUTOMATIONS,
  AUTOMATION_ACTION_TYPES,
  AUTOMATION_RULE_EVENTS,
} from './constants';

describe('sales pipeline automation controls', () => {
  it('exposes stage equality conditions and the stage-change event', () => {
    const condition = AUTOMATIONS.time_triggered.conditions.find(
      item => item.key === 'opportunity_stage'
    );
    expect(condition.filterOperators.map(operator => operator.value)).toEqual([
      'equal_to',
      'not_equal_to',
    ]);
    expect(
      AUTOMATION_RULE_EVENTS.some(
        event => event.key === 'opportunity_stage_changed'
      )
    ).toBe(true);
  });

  it('exposes move with a stage selector and creation without parameters', () => {
    expect(
      AUTOMATION_ACTION_TYPES.find(
        action => action.key === 'move_opportunity_stage'
      )
    ).toMatchObject({ inputType: 'search_select' });
    expect(
      AUTOMATION_ACTION_TYPES.find(
        action => action.key === 'create_opportunity'
      )
    ).toMatchObject({ inputType: null });
  });
});
