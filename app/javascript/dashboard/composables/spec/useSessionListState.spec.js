import { nextTick, ref } from 'vue';
import {
  resetSessionListState,
  useSessionListState,
} from '../useSessionListState';

const openAccount = id =>
  window.history.pushState({}, '', `/app/accounts/${id}/settings/labels`);

describe('useSessionListState', () => {
  beforeEach(() => {
    resetSessionListState();
    openAccount(1);
  });
  afterAll(() => window.history.pushState({}, '', '/'));

  it('keeps the value for the next visit', () => {
    useSessionListState('labels.search').value = 'vip';

    expect(useSessionListState('labels.search').value).toBe('vip');
    expect(useSessionListState('teams.search').value).toBe('');
  });

  it('does not share values between accounts', () => {
    useSessionListState('labels.search').value = 'vip';

    openAccount(2);
    expect(useSessionListState('labels.search').value).toBe('');

    openAccount(1);
    expect(useSessionListState('labels.search').value).toBe('vip');
  });

  it('drops a choice that no longer exists, once the choices load', async () => {
    useSessionListState('macros.folder', 'all').value = 'Ventas';
    const options = ref([{ value: 'all' }]);
    const folder = useSessionListState('macros.folder', 'all', { options });
    expect(folder.value).toBe('Ventas');

    options.value = [{ value: 'all' }, { value: 'Ventas' }];
    await nextTick();
    expect(folder.value).toBe('Ventas');

    options.value = [{ value: 'all' }, { value: 'Soporte' }];
    await nextTick();
    expect(folder.value).toBe('all');
  });
});
