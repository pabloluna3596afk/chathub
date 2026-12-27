import { computed, reactive, ref } from 'vue';
import { format, isValid, parseISO } from 'date-fns';
import { getRegexp } from 'shared/helpers/Validators';
import { useBusinessRulesStatusGuard } from './useBusinessRulesStatusGuard';
import { attributeBlank } from './useConversationRequiredAttributes';

export const resolveFieldKey = attribute =>
  `${attribute.attributeModel || 'conversation'}__${attribute.value}`;

const drafts = new Map();
const emptyValue = attribute => {
  if (attribute.type === 'multi_list') return [];
  if (attribute.type === 'checkbox') return null;
  return '';
};

export function useResolveAttributesForm() {
  const { checkStatusChange, allAttributeOptions } =
    useBusinessRulesStatusGuard();
  const context = ref(null);
  const base = ref(null);
  const initial = ref([]);
  const forced = ref([]);
  const values = reactive({});
  const errors = reactive({});
  const serverReasons = ref([]);
  const prompted = ref(new Set());
  const cacheKey = computed(
    () =>
      `${base.value?.account_id || context.value?.accountId}:${base.value?.id || context.value?.id}:${context.value?.status || 'resolved'}`
  );
  const seedValue = attribute => {
    const attrs =
      attribute.attributeModel === 'contact'
        ? base.value?.meta?.sender?.custom_attributes
        : base.value?.custom_attributes;
    const value = attrs?.[attribute.value];
    if (attribute.type === 'datetime' && value && isValid(parseISO(value)))
      return format(parseISO(value), "yyyy-MM-dd'T'HH:mm");
    return value;
  };
  const blank = attribute => {
    const key = resolveFieldKey(attribute);
    return attributeBlank(
      { [attribute.value]: key in values ? values[key] : seedValue(attribute) },
      attribute.value,
      attribute.type
    );
  };
  const draft = computed(() => {
    const conversation = { ...(base.value || {}) };
    const contact = { ...(conversation.meta?.sender || {}) };
    conversation.custom_attributes = { ...conversation.custom_attributes };
    contact.custom_attributes = { ...contact.custom_attributes };
    Object.entries(values).forEach(([key, value]) => {
      const [model, ...keyParts] = key.split('__');
      const attributeKey = keyParts.join('__');
      (model === 'contact' ? contact : conversation).custom_attributes[
        attributeKey
      ] = value;
    });
    conversation.meta = { ...conversation.meta, sender: contact };
    return conversation;
  });
  const guard = computed(() =>
    context.value?.conversation
      ? checkStatusChange(draft.value, context.value?.status || 'resolved')
      : { requiredAttributes: initial.value, missingAttributes: initial.value }
  );
  const required = computed(() => {
    const map = new Map();
    [...(guard.value.requiredAttributes || []), ...forced.value].forEach(
      attribute => map.set(resolveFieldKey(attribute), attribute)
    );
    return [...map.values()];
  });
  const fields = computed(() => {
    const map = new Map(
      required.value.map(attribute => [resolveFieldKey(attribute), attribute])
    );
    const selected = new Set();
    const dependencies = guard.value.dependencies || {};
    const include = key => {
      if (selected.has(key)) return;
      const attribute =
        map.get(key) ||
        allAttributeOptions.value.find(item => resolveFieldKey(item) === key);
      if (!attribute) return;
      map.set(key, attribute);
      selected.add(key);
      if (dependencies[key]) include(dependencies[key]);
    };
    required.value.forEach(attribute => {
      const key = resolveFieldKey(attribute);
      if (prompted.value.has(key) || blank(attribute)) include(key);
    });
    return [...selected].map(key => ({
      ...map.get(key),
      key,
      parent: selected.has(dependencies[key]) ? dependencies[key] : null,
    }));
  });
  const groups = computed(() => {
    const map = new Map(fields.value.map(field => [field.key, field]));
    const result = new Map();
    fields.value.forEach(field => {
      let root = field;
      const seen = new Set([field.key]);
      while (root.parent && !seen.has(root.parent)) {
        seen.add(root.parent);
        root = map.get(root.parent);
      }
      if (root.parent && seen.has(root.parent))
        root = fields.value.find(item => seen.has(item.key));
      if (!result.has(root.key)) result.set(root.key, { root, children: [] });
      if (field.key !== root.key) result.get(root.key).children.push(field);
    });
    return [...result.values()];
  });
  const missingCount = computed(() => fields.value.filter(blank).length);
  const valid = attribute => {
    const value = values[resolveFieldKey(attribute)];
    if (blank(attribute)) return false;
    if (
      attribute.regexPattern &&
      !getRegexp(attribute.regexPattern).test(value)
    )
      return false;
    if (['date', 'datetime'].includes(attribute.type))
      return isValid(parseISO(value));
    if (attribute.type === 'link') {
      try {
        return ['http:', 'https:'].includes(new URL(value).protocol);
      } catch {
        return false;
      }
    }
    return true;
  };
  const blocked = computed(() =>
    Boolean(
      guard.value.needsAssignee ||
        guard.value.forbiddenLabels?.length ||
        serverReasons.value.length
    )
  );
  const complete = computed(
    () =>
      !blocked.value &&
      fields.value.every(valid) &&
      !Object.values(errors).some(Boolean)
  );
  const sync = () => {
    const active = new Set(fields.value.map(field => field.key));
    fields.value.forEach(attribute => {
      prompted.value.add(attribute.key);
      if (!(attribute.key in values)) {
        values[attribute.key] = seedValue(attribute) ?? emptyValue(attribute);
      }
    });
    Object.keys(values).forEach(key => {
      if (!active.has(key)) {
        delete values[key];
        delete errors[key];
        prompted.value.delete(key);
      }
    });
    drafts.set(cacheKey.value, { ...values });
  };
  const setValue = (attribute, value) => {
    const previousFields = fields.value;
    values[resolveFieldKey(attribute)] = value;
    delete errors[resolveFieldKey(attribute)];
    previousFields.forEach(() => {
      const activeRequired = new Set(required.value.map(resolveFieldKey));
      previousFields.forEach(field => {
        if (field.parent && !activeRequired.has(field.key)) {
          delete values[field.key];
          delete errors[field.key];
          prompted.value.delete(field.key);
        }
      });
    });
    sync();
  };
  const open = (
    attributes = [],
    conversationValues = {},
    nextContext = {},
    contactValues = {}
  ) => {
    context.value = nextContext || {};
    const conversation = context.value.conversation;
    base.value = {
      ...conversation,
      custom_attributes: {
        ...conversation?.custom_attributes,
        ...conversationValues,
      },
      meta: {
        ...conversation?.meta,
        sender: {
          ...conversation?.meta?.sender,
          custom_attributes: {
            ...conversation?.meta?.sender?.custom_attributes,
            ...contactValues,
          },
        },
      },
    };
    initial.value = attributes;
    forced.value = [];
    serverReasons.value = [];
    prompted.value = new Set(
      attributes
        .filter(attribute =>
          attributeBlank(
            { [attribute.value]: seedValue(attribute) },
            attribute.value,
            attribute.type
          )
        )
        .map(resolveFieldKey)
    );
    Object.keys(values).forEach(key => delete values[key]);
    Object.keys(errors).forEach(key => delete errors[key]);
    Object.assign(values, drafts.get(cacheKey.value) || {});
    Object.keys(values).forEach(key => prompted.value.add(key));
    attributes.forEach(attribute => {
      const key = resolveFieldKey(attribute);
      if (!(key in values))
        values[key] = seedValue(attribute) ?? emptyValue(attribute);
    });
    sync();
  };
  const payload = () => {
    const attributes = {};
    const contactAttributes = {};
    fields.value.forEach(attribute => {
      const value = values[attribute.key];
      if (JSON.stringify(value) === JSON.stringify(seedValue(attribute)))
        return;
      (attribute.attributeModel === 'contact' ? contactAttributes : attributes)[
        attribute.value
      ] =
        attribute.type === 'datetime' && value
          ? new Date(value).toISOString()
          : value;
    });
    return { attributes, contactAttributes, context: context.value };
  };
  const addServerFields = details => {
    forced.value = [];
    serverReasons.value = [];
    (details || []).forEach(detail => {
      const definition = allAttributeOptions.value.find(
        attribute =>
          attribute.value === detail.attribute_key &&
          attribute.attributeModel ===
            (detail.attribute_model || 'conversation')
      );
      if (definition) {
        forced.value.push(definition);
        prompted.value.add(resolveFieldKey(definition));
      } else serverReasons.value.push(detail);
    });
    sync();
  };
  const saved = () => drafts.delete(cacheKey.value);
  return {
    context,
    values,
    errors,
    guard,
    fields,
    groups,
    missingCount,
    complete,
    serverReasons,
    open,
    sync,
    setValue,
    payload,
    addServerFields,
    saved,
    valid,
  };
}
