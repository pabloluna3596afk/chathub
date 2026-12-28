import { AUTOMATIONS, getAutomationDefinitions } from '../constants';
import {
  generateAutomationPayload,
  getConditionOptions,
} from 'dashboard/helper/automationHelper';

describe('contact label automation conditions', () => {
  it.each([
    'conversation_created',
    'message_created',
    'conversation_updated',
    'conversation_resolved',
    'conversation_opened',
    'time_triggered',
  ])('offers the same selection and operators on %s', event => {
    const conditions = getAutomationDefinitions()[event].conditions;
    expect(
      AUTOMATIONS[event].conditions.some(item => item.key === 'contact_labels')
    ).toBe(false);
    const conversation = conditions.find(item => item.key === 'labels');
    const contact = conditions.find(item => item.key === 'contact_labels');
    expect(contact.inputType).toBe(conversation.inputType);
    expect(contact.filterOperators).toEqual(conversation.filterOperators);
    expect(contact.name).toBe('CONTACT_LABELS');
    const labels = [
      { id: 1, title: 'vip' },
      { id: 2, title: 'partner' },
    ];
    expect(
      getConditionOptions({
        type: 'contact_labels',
        labels,
        customAttributes: [],
      })
    ).toEqual(
      getConditionOptions({ type: 'labels', labels, customAttributes: [] })
    );
  });

  it('reopens and saves both label targets and multiple values without rewriting the existing target', () => {
    const conditions = ['labels', 'contact_labels'].map(attributeKey => ({
      attribute_key: attributeKey,
      filter_operator: 'equal_to',
      values: [
        { id: 'vip', name: 'vip' },
        { id: 'partner', name: 'partner' },
      ],
      query_operator: 'and',
      custom_attribute_type: '',
    }));
    const payload = generateAutomationPayload({
      event_name: 'conversation_created',
      conditions,
      actions: [],
    });
    expect(payload.conditions.map(item => item.attribute_key)).toEqual([
      'labels',
      'contact_labels',
    ]);
    expect(payload.conditions.map(item => item.values)).toEqual([
      ['vip', 'partner'],
      ['vip', 'partner'],
    ]);
    expect(conditions[0].attribute_key).toBe('labels');
  });
});
