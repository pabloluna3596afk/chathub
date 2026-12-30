import { describe, expect, it } from 'vitest';
import { plainCannedContent } from './plainCannedContent';

const labels = {
  'contact.name': 'Nombre del contacto',
  'contact.custom_attribute': 'Dato personalizado',
};

describe('plainCannedContent', () => {
  it('shows readable names for variables', () => {
    expect(plainCannedContent('Hola {{ contact.name }}!', labels)).toBe(
      'Hola Nombre del contacto!'
    );
  });

  it('names custom attributes and unknown variables', () => {
    expect(
      plainCannedContent("{{ contact.custom_attribute['plan'] }}", labels)
    ).toBe('Dato personalizado: plan');
    expect(plainCannedContent('{{ account.city_name }}', labels)).toBe(
      'account city name'
    );
  });

  it('drops markdown marks and collapses lines', () => {
    expect(
      plainCannedContent('**Hola**\n\n[ver](https://example.com) `ok`', labels)
    ).toBe('Hola ver ok');
  });
});
