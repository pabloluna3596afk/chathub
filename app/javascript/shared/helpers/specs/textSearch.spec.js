import { includesText, picoSearch, stripAccents } from '../textSearch';

describe('textSearch', () => {
  it('finds text with or without accents, in any case', () => {
    expect(includesText('José Núñez', 'jose nunez')).toBe(true);
    expect(includesText('JOSE NUNEZ', 'josé núñez')).toBe(true);
    expect(includesText('Peña', 'Pena')).toBe(true);
    expect(includesText('Ana', 'jose')).toBe(false);
  });

  it('accepts missing text and outer spaces', () => {
    expect(includesText(null, 'a')).toBe(false);
    expect(includesText(undefined, '')).toBe(true);
    expect(includesText('Bogotá', ' bogota ')).toBe(true);
  });

  it('keeps the length and the case when stripping accents', () => {
    expect(stripAccents('ÁéÑ')).toBe('AeN');
  });

  it('ranks records ignoring accents and returns the original ones', () => {
    const records = [
      { id: 1, name: 'Atención', description: null },
      { id: 2, name: 'Ventas', description: 'Cotización rápida' },
    ];

    expect(picoSearch(records, 'atencion', ['name'])).toEqual([records[0]]);
    expect(picoSearch(records, 'atencion', ['name'])[0]).toBe(records[0]);
    expect(
      picoSearch(records, 'VENTAS', [
        { name: 'name', weight: 4 },
        'description',
      ])
    ).toEqual([records[1]]);
    expect(picoSearch(records, '  ', ['name'])).toBe(records);
  });
});
