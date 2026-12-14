import { createI18n } from 'vue-i18n';
import spanish from 'dashboard/i18n/locale/es/contact.json';
import english from 'dashboard/i18n/locale/en/contact.json';

it('preserves the approved Spanish contact owner copy and punctuation', () => {
  expect(spanish.CONTACT_OWNER).toMatchObject({
    HELP: 'Da prioridad al responsable cuando el contacto escribe y el agente está disponible.',
    OFFLINE: 'Cuando el contacto escribe y su responsable no está disponible',
    POLICIES: {
      normal: 'Aplicar las reglas de asignación habituales (Recomendado)',
      always: 'Asignar siempre al responsable, aunque no esté disponible',
    },
    RESERVE_HELP:
      'Si el responsable no está disponible al terminar la reserva, se aplican las reglas habituales.',
    AUTO_SET_HELP:
      'Si el contacto no tiene responsable, se asigna al agente que envía la primera respuesta pública de la conversación.',
    ERROR:
      'No se pudieron guardar los ajustes del responsable. Inténtalo de nuevo.',
    INVALID: 'Introduce un número entero entre 1 y 1440.',
    TAKE: 'Tomar conversación',
    TAKE_ERROR: 'No se pudo tomar la conversación. Inténtalo de nuevo.',
    FLOW_DISABLED:
      'El responsable del contacto está desactivado. Se conserva esta selección guardada; se usará la salida humana habitual. Elige otra opción para reemplazarla.',
    FILTER_DISABLED:
      'El responsable del contacto no está disponible. Retira el filtro de responsable para continuar.',
    REMOVE_TITLE: '¿Quitar responsable del contacto?',
    REMOVE_DESCRIPTION:
      'Este contacto quedará sin responsable. Puedes asignar uno de nuevo más adelante.',
  });
});

it.each([
  ['es', spanish, 'En espera de su responsable hasta 14:05.'],
  ['en', english, 'Waiting for the contact owner until 14:05.'],
])('renders the reservation time in %s', (locale, messages, expected) => {
  const { t } = createI18n({
    legacy: false,
    locale,
    messages: { [locale]: messages },
  }).global;
  expect(t('CONTACT_OWNER.WAITING', { hora: '14:05' })).toBe(expected);
});
