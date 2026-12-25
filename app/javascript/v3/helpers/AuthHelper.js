import Cookies from 'js-cookie';
import { DEFAULT_REDIRECT_URL } from 'dashboard/constants/globals';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { consumeReturnPath } from 'dashboard/helper/returnToHelper';

export const hasAuthCookie = () => {
  return !!Cookies.get('cw_d_session_info');
};

const getSSOAccountPath = ({ ssoAccountId, user }) => {
  const { accounts = [], account_id = null } = user || {};
  const ssoAccount = accounts.find(
    account => account.id === Number(ssoAccountId)
  );
  let accountPath = '';
  if (ssoAccount) {
    accountPath = `accounts/${ssoAccountId}`;
  } else if (accounts.length) {
    // If the account id is not found, redirect to the first account
    const accountId = account_id || accounts[0].id;
    accountPath = `accounts/${accountId}`;
  }
  return accountPath;
};

const capitalize = str =>
  str
    .split(/[._-]+/)
    .map(word => word.charAt(0).toUpperCase() + word.slice(1))
    .join(' ');

export const getCredentialsFromEmail = email => {
  const [localPart, domain] = email.split('@');
  const namePart = localPart.split('+')[0];
  return {
    fullName: capitalize(namePart),
    accountName: capitalize(domain.split('.')[0]),
  };
};

export const getReturnURLOrDefault = (user, fallback = '/app') =>
  consumeReturnPath(user) || fallback;

export const getLoginRedirectURL = ({
  ssoAccountId,
  ssoConversationId,
  redirectUrl,
  user,
}) => {
  const accountPath = getSSOAccountPath({ ssoAccountId, user });
  // Always consumed, so it can never be reused by a later sign-in.
  const returnPath = consumeReturnPath(user);
  if (accountPath) {
    if (redirectUrl === 'settings/integrations/shopify') {
      return frontendURL(`${accountPath}/${redirectUrl}`);
    }
    if (ssoConversationId) {
      return frontendURL(`${accountPath}/conversations/${ssoConversationId}`);
    }
    if (returnPath) return returnPath;
    return frontendURL(`${accountPath}/dashboard`);
  }
  return DEFAULT_REDIRECT_URL;
};

const RATE_LIMIT_MESSAGE = /^Too many requests/i;

// The server answers 429 before Rails can translate it, so the copy lives here.
export const isRateLimited = error =>
  error?.response?.status === 429 ||
  RATE_LIMIT_MESSAGE.test(error?.message || '');
