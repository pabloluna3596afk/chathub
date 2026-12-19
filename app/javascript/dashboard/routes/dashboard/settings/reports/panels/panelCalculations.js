export const MAX_CALCULATIONS = 30;
const MAX_CALCULATION_DEPTH = 10;

export const calculationDependencies = (
  id,
  definitions,
  visited = new Set()
) => {
  if (visited.has(id)) return [];
  visited.add(id);
  const item = definitions.get(id);
  if (!item) return [];
  return [
    item,
    ...['left', 'right'].flatMap(side => {
      const operand = item.expression[side];
      const reference = operand.ref || operand.aggregate?.ref;
      return reference
        ? calculationDependencies(reference, definitions, visited)
        : [];
    }),
  ];
};

export const calculationType = (item, definitions, catalog, visiting = []) => {
  if (visiting.includes(item.id)) throw new Error('calculation_cycle');
  if (visiting.length >= MAX_CALCULATION_DEPTH)
    throw new Error('calculation_depth');
  const operandType = operand => {
    if (item.scope === 'metric' && operand.aggregate) {
      const target = definitions.find(
        value => value.id === operand.aggregate.ref
      );
      if (
        !target ||
        target.scope !== 'record' ||
        !['sum', 'avg', 'min', 'max'].includes(operand.aggregate.operation)
      )
        throw new Error('incompatible_type');
      const result = calculationType(target, definitions, catalog, [
        ...visiting,
        item.id,
      ]);
      if (result.unit === 'percent' && operand.aggregate.operation === 'sum')
        throw new Error('incompatible_type');
      return { ...result, entity: null };
    }
    if (Object.hasOwn(operand, 'value') && Number.isFinite(operand.value))
      return { unit: 'number', entity: null };
    if (operand.ref) {
      const target = definitions.find(value => value.id === operand.ref);
      if (!target || target.scope !== item.scope)
        throw new Error('incompatible_type');
      return calculationType(target, definitions, catalog, [
        ...visiting,
        item.id,
      ]);
    }
    if (item.scope === 'metric' && catalog.metrics?.[operand.metric])
      return { unit: 'number', entity: null };
    const field = catalog.attributes?.find(
      value => value.id === operand.attribute_id
    );
    if (
      item.scope !== 'record' ||
      !field ||
      !['number', 'currency', 'percent'].includes(field.type)
    )
      throw new Error('incompatible_type');
    if (field.type === 'currency' && !field.unit)
      throw new Error('incompatible_unit');
    return { unit: field.unit || field.type, entity: field.entity };
  };
  const left = operandType(item.expression.left);
  const right = operandType(item.expression.right);
  const entities = [...new Set([left.entity, right.entity].filter(Boolean))];
  if (entities.length > 1 || (item.scope === 'record' && !entities.length))
    throw new Error('incompatible_type');
  const units = [left.unit, right.unit];
  let unit;
  switch (item.expression.operator) {
    case 'add':
    case 'subtract':
      if (left.unit === right.unit) unit = left.unit;
      break;
    case 'multiply':
      if (units.includes('number'))
        unit = units.find(value => value !== 'number') || 'number';
      break;
    case 'divide':
      if (left.unit === right.unit) unit = 'number';
      else if (right.unit === 'number') unit = left.unit;
      break;
    default:
      throw new Error('invalid_shape');
  }
  if (!unit) throw new Error('incompatible_unit');
  return { unit, entity: entities[0] || null };
};

export const calculationSources = (item, definitions, catalog) => {
  if (item.scope === 'record') return ['attributes'];
  const sources = ['left', 'right'].flatMap(side => {
    const operand = item.expression[side];
    if (operand.ref)
      return calculationSources(
        definitions.find(value => value.id === operand.ref),
        definitions,
        catalog
      );
    if (operand.aggregate) return ['attributes'];
    return operand.metric ? [catalog.metrics[operand.metric]] : [];
  });
  return [...new Set(sources)];
};

export const calculationGroupEntities = (item, definitions, catalog) => {
  if (item.scope === 'record')
    return [calculationType(item, definitions, catalog).entity];
  return [
    ...new Set(
      ['left', 'right'].flatMap(side => {
        const operand = item.expression[side];
        const ref = operand.ref || operand.aggregate?.ref;
        if (ref)
          return calculationGroupEntities(
            definitions.find(value => value.id === ref),
            definitions,
            catalog
          );
        return operand.metric
          ? [operand.metric === 'contacts_count' ? 'contact' : 'conversation']
          : [];
      })
    ),
  ];
};

export const calculationCatalog = (catalog, definitions) => ({
  ...catalog,
  calculations: definitions.map(item => {
    try {
      return {
        ...item,
        ...calculationType(item, definitions, catalog),
        sources: calculationSources(item, definitions, catalog),
        groupEntities: calculationGroupEntities(item, definitions, catalog),
      };
    } catch {
      return { ...item, unavailable: true };
    }
  }),
});
