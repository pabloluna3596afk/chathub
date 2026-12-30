import { salesErrorText } from '../salesError';

describe('sales API error messages', () => {
  it('uses the UI translation for a duplicate catalog name even when the server message is English', () => {
    const error = {
      response: {
        data: {
          error: 'catalog_name_taken',
          message: 'Name has already been taken',
          attributes: ['name'],
        },
      },
    };
    const t = key =>
      key === 'SALES_PIPELINE.SETTINGS.NAME_TAKEN'
        ? 'Este nombre ya está en uso. Elige otro nombre.'
        : key;
    expect(salesErrorText(error, t)).toBe(
      'Este nombre ya está en uso. Elige otro nombre.'
    );
  });
  it('preserves other validation messages and hides unknown technical error codes', () => {
    expect(
      salesErrorText(
        { response: { data: { message: 'Localized validation' } } },
        key => key
      )
    ).toBe('Localized validation');
    expect(
      salesErrorText({ response: { data: { error: 'SQL error' } } }, key => key)
    ).toBe('SALES_PIPELINE.ACTION_ERROR');
  });
});
