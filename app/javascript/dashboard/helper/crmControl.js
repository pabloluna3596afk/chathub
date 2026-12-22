import { CRM_CONTROL_HEIGHT, CRM_RAISED_SURFACE } from './crmSurface';

export const CRM_FIELD_CLASS = `${CRM_RAISED_SURFACE} ${CRM_CONTROL_HEIGHT} !min-h-0 !rounded-md !border-0 !px-3 !py-1.5 !text-[0.8125rem] !font-normal !leading-4 !text-crm-menu-strong dark:!text-crm-menu-strong-dark placeholder:!text-crm-menu-text dark:placeholder:!text-crm-menu-text-dark focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-brand disabled:cursor-not-allowed disabled:opacity-60`;

export const CRM_BUTTON_CLASS = `${CRM_CONTROL_HEIGHT} !rounded-md !text-[0.8125rem] !font-normal !leading-4`;

export const CRM_PRIMARY_BUTTON_CLASS = `${CRM_BUTTON_CLASS} !bg-n-blue-11 !text-white hover:!bg-n-blue-12 dark:!text-crm-menu-dark`;
