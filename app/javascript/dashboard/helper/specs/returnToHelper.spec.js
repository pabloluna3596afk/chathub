import {
  RETURN_TO_TTL,
  clearReturnPath,
  consumeReturnPath,
  sanitizeReturnPath,
  saveCurrentLocationAsReturnPath,
  saveReturnPath,
} from '../returnToHelper';

const user = { accounts: [{ id: 1 }, { id: 5 }] };

describe('returnToHelper', () => {
  beforeEach(() => {
    window.localStorage.clear();
    vi.useFakeTimers();
  });
  afterEach(() => {
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  describe('sanitizeReturnPath', () => {
    it('keeps internal app paths with query and hash', () => {
      expect(
        sanitizeReturnPath('/app/accounts/1/settings/macros/3?tab=a#top')
      ).toBe('/app/accounts/1/settings/macros/3?tab=a#top');
    });

    it.each([
      ['another domain', 'https://evil.test/app/accounts/1/dashboard'],
      ['protocol-relative', '//evil.test/app/'],
      ['protocol-relative inside app', '/app//evil.test'],
      ['javascript scheme', ['java', 'script:alert(1)'].join('')],
      ['backslash trick', '/app/\\evil.test'],
      ['control characters', '/app/accounts/1/\n'],
      ['outside /app/', '/api/v1/profile'],
      ['no path', ''],
      ['not a string', null],
      ['login page', '/app/login'],
      ['login with query', '/app/login?email=a'],
      ['sso login', '/app/login/sso'],
      ['signup page', '/app/auth/signup'],
      ['password reset', '/app/auth/password/edit'],
      ['shopify link', '/app/shopify-link'],
      ['too long', `/app/${'a'.repeat(3000)}`],
    ])('rejects %s', (_label, value) => {
      expect(sanitizeReturnPath(value)).toBe('');
    });
  });

  describe('save and consume', () => {
    it('opens the saved path once', () => {
      saveReturnPath('/app/accounts/1/settings/macros/3');
      expect(consumeReturnPath(user)).toBe('/app/accounts/1/settings/macros/3');
      expect(consumeReturnPath(user)).toBe('');
    });

    it('saves the page the person was on', () => {
      vi.stubGlobal('location', {
        pathname: '/app/accounts/5/contacts',
        search: '?page=2',
        hash: '#x',
      });
      expect(saveCurrentLocationAsReturnPath()).toBe(true);
      expect(consumeReturnPath(user)).toBe('/app/accounts/5/contacts?page=2#x');
    });

    it('expires after about 30 minutes', () => {
      saveReturnPath('/app/accounts/1/dashboard');
      vi.advanceTimersByTime(RETURN_TO_TTL + 1);
      expect(consumeReturnPath(user)).toBe('');
    });

    it('is still valid just before it expires', () => {
      saveReturnPath('/app/accounts/1/dashboard');
      vi.advanceTimersByTime(RETURN_TO_TTL - 1000);
      expect(consumeReturnPath(user)).toBe('/app/accounts/1/dashboard');
    });

    it('goes home when the person has no access to that account', () => {
      saveReturnPath('/app/accounts/99/settings/macros/3');
      expect(consumeReturnPath(user)).toBe('');
      expect(window.localStorage.getItem('returnToAfterLogin')).toBeNull();
    });

    it('goes home when there are no accounts at all', () => {
      saveReturnPath('/app/accounts/1/dashboard');
      expect(consumeReturnPath({})).toBe('');
    });

    it('never saves an unsafe path and drops an old one', () => {
      saveReturnPath('/app/accounts/1/dashboard');
      expect(saveReturnPath('//evil.test')).toBe(false);
      expect(consumeReturnPath(user)).toBe('');
    });

    it('ignores tampered storage', () => {
      window.localStorage.setItem(
        'returnToAfterLogin',
        JSON.stringify({
          path: 'https://evil.test',
          expiresAt: Date.now() + 1e6,
        })
      );
      expect(consumeReturnPath(user)).toBe('');
      window.localStorage.setItem('returnToAfterLogin', '{broken');
      expect(consumeReturnPath(user)).toBe('');
    });

    it('is forgotten on purpose', () => {
      saveReturnPath('/app/accounts/1/dashboard');
      clearReturnPath();
      expect(consumeReturnPath(user)).toBe('');
    });
  });
});
