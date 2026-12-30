import { addDaysKey } from 'dashboard/helper/calendarTime';
import { variableSegments } from 'dashboard/components-next/whatsapp/variableSegments';

// Keep these preview-only examples aligned with Calendar::TemplateDefinitions.
const EXAMPLES = {
  es: {
    nombre: 'María',
    cita: 'Consulta con Ana',
    hora: '10:00',
  },
  en: {
    nombre: 'Maria',
    cita: 'Consultation with Ana',
    hora: '10:00',
  },
};

const examplesFor = language => {
  const tomorrow = addDaysKey(
    new Date().toLocaleDateString('en-CA', { timeZone: 'America/Guayaquil' }),
    1
  );
  return {
    ...EXAMPLES[language],
    fecha: new Intl.DateTimeFormat(language, {
      dateStyle: 'short',
      timeZone: 'UTC',
    }).format(new Date(`${tomorrow}T12:00:00Z`)),
  };
};

export const fillExamples = (body, language) =>
  body.replace(
    /{{\s*(nombre|cita|fecha|hora)\s*}}/g,
    (_, variable) => examplesFor(language)[variable]
  );

export const exampleSegments = (body, language) =>
  variableSegments(body, examplesFor(language));
