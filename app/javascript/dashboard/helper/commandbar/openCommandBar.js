import { useCommandBar } from '@chatwoot/jumpbar';

export const openCommandBar = ({ page } = {}) => {
  useCommandBar().open({ page });
};
