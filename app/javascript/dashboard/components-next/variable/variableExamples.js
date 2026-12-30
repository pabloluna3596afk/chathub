// One fictional customer is used wherever the catalog needs sample data.
export const VARIABLE_EXAMPLES = {
  'contact.name': 'Camila Torres',
  'contact.first_name': 'Camila',
  'contact.last_name': 'Torres',
  'contact.phone': '+593 99 123 4567',
  'contact.phone_number': '+593 99 123 4567',
  'contact.email': 'camila@example.com',
  'contact.company_name': 'Acme',
  'contact.city': 'Guayaquil',
  'contact.country_code': 'EC',
  'contact.document_number': '1234567890',
  'contact.identifier': 'camila',
  'contact.id': '24',
  'agent.name': 'Ana',
  'agent.first_name': 'Ana',
  'agent.last_name': 'López',
  'agent.email': 'ana@example.com',
  'agent.available_name': 'Ana',
  'contact.assigned_agent.name': 'Ana',
  'conversation.id': '120',
  'conversation.display_id': '120',
  'account.name': 'Acme',
  'inbox.name': 'Atención al cliente',
  'inbox.business_name': 'Acme',
  'company.name': 'Acme',
  'company.domain': 'example.com',
  'assistant.name': 'Ana',
  'appointment.date': '30/12/2026',
  'appointment.time': '10:00',
  'appointment.datetime': '30/12/2026 10:00',
  'appointment.topic': 'Consulta',
  'date.today': '29/12/2026',
  'date.tomorrow': '30/12/2026',
};

export const variableExample = (binding, t) =>
  binding.example ??
  VARIABLE_EXAMPLES[binding.reference?.path] ??
  VARIABLE_EXAMPLES[binding.canonicalPath] ??
  VARIABLE_EXAMPLES[binding.key] ??
  t(
    `VARIABLES.EXAMPLES.${['number', 'date', 'checkbox'].includes(binding.type) ? binding.type.toUpperCase() : 'TEXT'}`
  );

export const variableGroup = binding => {
  const group = binding.group || binding.scope;
  if (group !== 'system') return group;
  const path = binding.reference?.path || '';
  if (path.startsWith('contact.')) return 'contact';
  if (path.startsWith('conversation.') || path.startsWith('message.'))
    return 'conversation';
  if (path.startsWith('agent.')) return 'assistant';
  if (path.startsWith('date.')) return 'appointment';
  return 'company';
};

export const withVariableExamples = (text, values = VARIABLE_EXAMPLES) =>
  String(text ?? '').replace(
    /\{\{\s*([^{}]+?)\s*\}\}/g,
    (match, key) => values[key] ?? match
  );
