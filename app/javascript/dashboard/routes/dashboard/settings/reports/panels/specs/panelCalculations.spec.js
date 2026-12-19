import {
  calculationType,
  calculationCatalog,
  calculationDependencies,
} from '../panelCalculations';
import {
  blockCalculations,
  blockTitle,
  calculationKey,
  blockDates,
} from '../panelBlocks';

const catalog = {
  attributes: [
    {
      id: '1',
      label: 'Importe',
      type: 'currency',
      unit: 'USD',
      entity: 'conversation',
    },
    {
      id: '2',
      label: 'Descuento',
      type: 'currency',
      unit: 'USD',
      entity: 'conversation',
    },
    {
      id: '3',
      label: 'Otra moneda',
      type: 'currency',
      unit: 'EUR',
      entity: 'conversation',
    },
    { id: '4', label: 'Texto', type: 'text', entity: 'conversation' },
  ],
  metrics: {
    confirmed_count: 'appointments',
    appointments_count: 'appointments',
  },
};
const net = {
  id: 'net',
  name: 'Neto',
  scope: 'record',
  expression: {
    operator: 'subtract',
    left: { attribute_id: '1' },
    right: { attribute_id: '2' },
  },
};

describe('saved panel calculations', () => {
  it('derives the result entity and currency', () => {
    expect(calculationType(net, [net], catalog)).toEqual({
      entity: 'conversation',
      unit: 'USD',
    });
  });
  it.each(['3', '4', 'foreign'])('rejects incompatible operands %s', id => {
    const invalid = {
      ...net,
      expression: { ...net.expression, right: { attribute_id: id } },
    };
    expect(() => calculationType(invalid, [invalid], catalog)).toThrow();
  });
  it('rejects indirect cycles', () => {
    const first = {
      ...net,
      expression: { ...net.expression, left: { ref: 'other' } },
    };
    const other = {
      ...net,
      id: 'other',
      expression: { ...net.expression, left: { ref: 'net' } },
    };
    expect(() => calculationType(first, [first, other], catalog)).toThrow(
      'calculation_cycle'
    );
  });
  it('offers record aggregations using the shared block catalog and titles', () => {
    const enriched = calculationCatalog(catalog, [net]);
    const options = blockCalculations(enriched, 'calculated', key => key);
    expect(options.map(item => item.operation)).toEqual([
      'sum',
      'avg',
      'min',
      'max',
    ]);
    const block = {
      kind: 'number',
      data_source: 'calculated',
      calculation: 'net',
      operation: 'sum',
      auto_title: true,
    };
    expect(calculationKey(block)).toBe('net:sum');
    expect(blockTitle({ block }, enriched, key => key)).toContain('Neto');
  });
  it('offers a formula between metrics without averaging group percentages', () => {
    const metric = {
      id: 'ratio',
      name: 'Confirmadas / Total',
      scope: 'metric',
      expression: {
        operator: 'divide',
        left: { metric: 'confirmed_count' },
        right: { metric: 'appointments_count' },
      },
    };
    const enriched = calculationCatalog(catalog, [metric]);
    expect(enriched.calculations[0].unit).toBe('number');
    expect(
      blockDates(
        enriched,
        { data_source: 'calculated', calculation: 'ratio' },
        key => key
      ).map(item => item.value)
    ).toEqual(['appointment_start', 'event']);
    expect(
      blockCalculations(enriched, 'calculated', key => key)[0]
    ).toMatchObject({ calculation: 'ratio', operation: null });
  });
});

it('collects only referenced calculations, including aggregates, without duplicates', () => {
  const base = {
    id: 'base',
    expression: { left: { value: 1 }, right: { value: 2 } },
  };
  const aggregate = {
    id: 'aggregate',
    expression: {
      left: { aggregate: { ref: 'base', operation: 'sum' } },
      right: { ref: 'base' },
    },
  };
  const unrelated = {
    id: 'other',
    expression: { left: { value: 0 }, right: { value: 3 } },
  };
  const definitions = new Map(
    [base, aggregate, unrelated].map(item => [item.id, item])
  );
  expect(
    calculationDependencies('aggregate', definitions).map(item => item.id)
  ).toEqual(['aggregate', 'base']);
});
