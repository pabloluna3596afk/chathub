import { amountFromField, amountToField } from '../saleAmount';

describe('sale amount fields', () => {
  it.each([
    ['650.0', '650.00'],
    ['1850.55', '1850.55'],
    [0, '0.00'],
    [null, ''],
    ['', ''],
  ])('shows %s as "%s"', (amount, text) => {
    expect(amountToField(amount)).toBe(text);
  });

  it.each([
    ['650.00', 650],
    ['1850.55', 1850.55],
    [' 10,5 ', 10.5],
    ['9999999.99', 9999999.99],
    ['', null],
    ['1,200', undefined],
    ['1.200,50', undefined],
    ['10000000', undefined],
    ['-5', undefined],
    ['abc', undefined],
  ])('reads "%s" as %s', (text, amount) => {
    expect(amountFromField(text)).toBe(amount);
  });
});
