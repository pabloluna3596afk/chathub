import { ref } from 'vue';
import { useAccount } from 'dashboard/composables/useAccount';
import { useMapGetter } from 'dashboard/composables/store';
import { useResolveAttributesForm } from '../useResolveAttributesForm';

vi.mock('dashboard/composables/store');
vi.mock('dashboard/composables/useAccount');
const definitions = ['root', 'middle', 'leaf', 'other', 'visit'].map(key => ({
  attributeKey: key,
  attributeDisplayName: key,
  attributeDisplayType: key === 'visit' ? 'datetime' : 'text',
}));
let settings;
let conversation;

describe('resolution form with account rules', () => {
  beforeEach(() => {
    settings = {
      conversation_required_attributes: ['root'],
      business_rules: [],
    };
    conversation = {
      id: Math.random(),
      account_id: 1,
      custom_attributes: {},
      meta: { sender: {} },
    };
    useAccount.mockReturnValue({ currentAccount: ref({ settings }) });
    useMapGetter.mockImplementation(key =>
      ref(key === 'attributes/getConversationAttributes' ? definitions : [])
    );
  });

  it.each([[['root']], [['root', 'other']]])(
    'counts and retains the requested fields %j',
    keys => {
      settings.conversation_required_attributes = keys;
      const form = useResolveAttributesForm();
      form.open([], {}, { conversation });
      expect(form.missingCount.value).toBe(keys.length);
      keys.forEach(key => form.setValue({ value: key }, 'filled'));
      expect(form.missingCount.value).toBe(0);
      expect(form.fields.value).toHaveLength(keys.length);
      expect(form.complete.value).toBe(true);
    }
  );

  it('expands two levels at one indentation and discards inactive edits', () => {
    settings.business_rules = [
      {
        type: 'if_attribute_then_require',
        config: {
          when_attribute: 'root',
          when_values: ['sale'],
          require_attribute_keys: ['middle'],
        },
      },
      {
        type: 'if_attribute_then_require',
        config: {
          when_attribute: 'middle',
          when_values: ['card'],
          require_attribute_keys: ['leaf'],
        },
      },
    ];
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    expect(form.fields.value.map(field => field.value)).toEqual(['root']);
    form.setValue({ value: 'root' }, 'sale');
    expect(form.groups.value[0].children.map(field => field.value)).toEqual([
      'middle',
    ]);
    form.setValue({ value: 'middle' }, 'card');
    expect(form.groups.value[0].children.map(field => field.value)).toEqual([
      'middle',
      'leaf',
    ]);
    form.setValue({ value: 'leaf' }, 'draft');
    form.setValue({ value: 'root' }, 'no answer');
    expect(form.fields.value.map(field => field.value)).toEqual(['root']);
    expect(form.payload().attributes).toEqual({ root: 'no answer' });
    expect(form.values).not.toHaveProperty('conversation__leaf');
  });

  it('keeps saved triggers visible without clearing saved inactive values', () => {
    settings.business_rules = [
      {
        type: 'if_attribute_then_require',
        config: {
          when_attribute: 'root',
          when_values: ['sale'],
          require_attribute_keys: ['middle', 'leaf'],
        },
      },
    ];
    conversation.custom_attributes = { root: 'sale', leaf: 'saved' };
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    expect(form.fields.value.map(field => field.value)).toEqual([
      'root',
      'middle',
    ]);
    form.setValue({ value: 'root' }, 'no answer');
    expect(form.payload().attributes).toEqual({ root: 'no answer' });
    expect(conversation.custom_attributes.leaf).toBe('saved');
  });

  it('restores drafts only for the same conversation', () => {
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    form.setValue({ value: 'root' }, 'draft');
    const reopened = useResolveAttributesForm();
    reopened.open([], {}, { conversation });
    expect(reopened.values.conversation__root).toBe('draft');
    reopened.open(
      [],
      {},
      { conversation: { ...conversation, id: 'different' } }
    );
    expect(reopened.values.conversation__root).toBe('');
  });

  it('adds unexpected server fields and represents nonfield blockers separately', () => {
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    form.setValue({ value: 'root' }, 'draft');
    form.addServerFields([
      { attribute_key: 'other', attribute_model: 'conversation' },
    ]);
    expect(form.fields.value.map(field => field.value)).toContain('other');
    expect(form.values.conversation__root).toBe('draft');
    form.addServerFields([{ code: 'require_assignee_on_status' }]);
    expect(form.serverReasons.value).toHaveLength(1);
    expect(form.complete.value).toBe(false);
    expect(form.fields.value.some(field => !field.value)).toBe(false);
  });

  it('restores an unexpected server field draft when the server asks for it again', () => {
    const detail = { attribute_key: 'other', attribute_model: 'conversation' };
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    form.setValue({ value: 'root' }, 'saved');
    form.addServerFields([detail]);
    form.setValue({ value: 'other' }, 'delivery draft');
    conversation.custom_attributes = { root: 'saved' };
    const reopened = useResolveAttributesForm();
    reopened.open([], {}, { conversation });
    reopened.addServerFields([detail]);
    expect(reopened.values.conversation__other).toBe('delivery draft');
    expect(reopened.payload().attributes).toEqual({ other: 'delivery draft' });
    expect(reopened.complete.value).toBe(true);
  });

  it('does not turn untouched saved fields into prompts when reopening', () => {
    settings.conversation_required_attributes = ['root', 'leaf'];
    conversation.custom_attributes = { leaf: 'saved' };
    const attributes = ['root', 'leaf'].map(value => ({
      value,
      type: 'text',
      attributeModel: 'conversation',
    }));
    const form = useResolveAttributesForm();
    form.open(attributes, conversation.custom_attributes, { conversation });
    expect(form.fields.value.map(field => field.value)).toEqual(['root']);
    const reopened = useResolveAttributesForm();
    reopened.open(attributes, conversation.custom_attributes, { conversation });
    expect(reopened.fields.value.map(field => field.value)).toEqual(['root']);
  });

  it('terminates with circular dependencies', () => {
    settings.business_rules = [
      {
        type: 'if_attribute_then_require',
        config: {
          when_attribute: 'root',
          when_values: ['yes'],
          require_attribute_keys: ['middle'],
        },
      },
      {
        type: 'if_attribute_then_require',
        config: {
          when_attribute: 'middle',
          when_values: ['yes'],
          require_attribute_keys: ['root'],
        },
      },
    ];
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    form.setValue({ value: 'root' }, 'yes');
    form.setValue({ value: 'middle' }, 'yes');
    expect(form.groups.value).toHaveLength(1);
    expect(form.fields.value).toHaveLength(2);
  });

  it('honors conditions before legacy when values', () => {
    settings.business_rules = [
      {
        type: 'if_attribute_then_require',
        conditions: [
          {
            attribute_key: 'root',
            filter_operator: 'equal_to',
            values: ['other'],
          },
        ],
        config: {
          when_attribute: 'root',
          when_values: ['sale'],
          require_attribute_keys: ['middle'],
        },
      },
    ];
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    form.setValue({ value: 'root' }, 'sale');
    expect(form.fields.value).toHaveLength(1);
  });

  it('validates and serializes datetimes with a timezone', () => {
    settings.conversation_required_attributes = ['visit'];
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    form.setValue({ value: 'visit' }, 'bad date');
    expect(form.complete.value).toBe(false);
    form.setValue({ value: 'visit' }, '2026-12-02T08:30');
    expect(form.complete.value).toBe(true);
    expect(form.payload().attributes.visit).toBe(
      new Date(2026, 11, 2, 8, 30).toISOString()
    );
  });

  it('keeps a contact trigger separate from a conversation field with the same key', () => {
    settings.conversation_required_attributes = [];
    settings.business_rules = [
      {
        type: 'require_attributes_on_status',
        config: { status: 'resolved', contact_attribute_keys: ['root'] },
      },
      {
        type: 'if_attribute_then_require',
        config: {
          when_attribute: 'root',
          when_attribute_model: 'contact',
          when_values: ['yes'],
          require_attribute_keys: ['leaf'],
        },
      },
    ];
    useMapGetter.mockImplementation(key =>
      ref(
        key === 'attributes/getContactAttributes'
          ? [definitions[0]]
          : definitions
      )
    );
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    form.setValue({ value: 'root', attributeModel: 'contact' }, 'yes');
    expect(form.groups.value[0].root.key).toBe('contact__root');
    expect(form.groups.value[0].children[0].key).toBe('conversation__leaf');
    expect(form.payload().contactAttributes).toEqual({ root: 'yes' });
    expect(form.payload().attributes).not.toHaveProperty('root');
  });

  it('preserves valid account attribute keys containing double underscores', () => {
    const definition = {
      attributeKey: 'sale__type',
      attributeDisplayName: 'Sale type',
      attributeDisplayType: 'text',
    };
    settings.conversation_required_attributes = ['sale__type'];
    settings.business_rules = [
      {
        type: 'if_attribute_then_require',
        config: {
          when_attribute: 'sale__type',
          when_values: ['yes'],
          require_attribute_keys: ['leaf'],
        },
      },
    ];
    useMapGetter.mockImplementation(key =>
      ref(
        key === 'attributes/getConversationAttributes'
          ? [...definitions, definition]
          : []
      )
    );
    const form = useResolveAttributesForm();
    form.open([], {}, { conversation });
    form.setValue({ value: 'sale__type' }, 'yes');
    expect(form.groups.value[0].children[0].value).toBe('leaf');
    expect(form.payload().attributes.sale__type).toBe('yes');
  });
});
