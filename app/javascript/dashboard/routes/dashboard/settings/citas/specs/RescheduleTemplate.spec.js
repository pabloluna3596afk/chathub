import { buildTemplateState } from '../useCitasPanel';

describe('reschedule template catalog', () => {
  it('counts the fourth function returned by the server for a WhatsApp destination', () => {
    const results = Object.fromEntries(
      ['confirmation', 'cancellation', 'reminder', 'reschedule'].map(key => [
        key,
        {
          destinations: [
            {
              waba_id: 'business',
              state: 'usable',
              channels: [{ name: 'Appointments' }],
            },
          ],
        },
      ])
    );
    const state = buildTemplateState({ results });
    expect(state.functions).toHaveLength(4);
    expect(state.functions.every(item => item.aggregate === 'approved')).toBe(
      true
    );
    expect(state.accounts[0].templates.reschedule.state).toBe('approved');
  });
});
