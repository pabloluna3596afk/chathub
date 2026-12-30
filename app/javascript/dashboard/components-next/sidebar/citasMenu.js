export const buildCitasMenu = ({
  isAdmin,
  hasCalendars,
  t,
  accountScopedRoute,
}) =>
  isAdmin && hasCalendars
    ? [
        {
          name: 'Settings Calendars',
          label: t('SIDEBAR.CITAS'),
          icon: 'i-lucide-calendar-days',
          to: accountScopedRoute('settings_calendars'),
        },
      ]
    : [];
