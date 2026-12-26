import { createI18n } from 'vue-i18n';
import es from 'dashboard/i18n/locale/es/macros.json';
import en from 'dashboard/i18n/locale/en/macros.json';
import { describeMacroActions } from '../macroDescription';
import { MACRO_ACTION_TYPES } from '../constants';

const options = {
  add_label: [
    { id: 'citas', name: 'citas' },
    { id: 'pagos', name: 'pagos' },
  ],
  remove_label: [{ id: 'citas', name: 'citas' }],
  assign_team: [{ id: 4, name: 'Laboratorio' }],
  assign_agent: [
    { id: 'captain', name: 'Captain' },
    { id: 9, name: 'Ana' },
  ],
  change_priority: [{ id: 'high', name: 'Alta' }],
};

const translator = locale =>
  createI18n({ legacy: false, locale, messages: { es, en } }).global.t;
const describeIn = (locale, actions) =>
  describeMacroActions(actions, {
    optionsFor: name => options[name],
    t: translator(locale),
  });
const action = (name, ...params) => ({
  action_name: name,
  action_params: params,
});
const say = (name, ...params) => describeIn('es', [action(name, ...params)]);

describe('describeMacroActions', () => {
  it('tells the actions in order with their real names', () => {
    expect(
      describeIn('es', [
        action('send_message', 'Hola'),
        action('add_label', 'citas'),
        action('assign_team', 4),
        action('assign_agent', 9),
        action('resolve_conversation'),
        action('add_private_note', 'Revisar'),
      ])
    ).toBe(
      'Envía un mensaje › Añade la etiqueta citas › Asigna al equipo Laboratorio › Asigna a Ana › Resuelve la conversación › Deja una nota privada'
    );
  });

  it.each(['es', 'en'])('has a sentence for every action in %s', locale => {
    MACRO_ACTION_TYPES.forEach(({ key }) => {
      const sentence = describeIn(locale, [action(key)]);
      expect(sentence, key).toBeTruthy();
      expect(sentence, key).not.toMatch(/MACROS\.|\{|\|/);
    });
  });

  it('drops the name of what no longer exists', () => {
    expect(say('add_label', 'vieja')).toBe('Añade una etiqueta');
    expect(say('remove_label', 'vieja')).toBe('Quita una etiqueta');
    expect(say('assign_team', 99)).toBe('Asigna un equipo');
    expect(say('assign_agent', 99)).toBe('Asigna un agente');
    expect(say('change_priority', 'otra')).toBe('Cambia la prioridad');
    expect(say('add_label', 'vieja', 'pagos')).toBe('Añade la etiqueta pagos');
  });

  it('joins several labels and reads ids stored as text', () => {
    expect(say('add_label', 'citas', 'pagos')).toBe(
      'Añade las etiquetas citas, pagos'
    );
    expect(say('assign_team', '4')).toBe('Asigna al equipo Laboratorio');
  });

  it('understands the values that are not a person or a team', () => {
    expect(say('assign_agent', 'self')).toBe('Asigna a quien usa la macro');
    expect(say('assign_agent', 'captain')).toBe('Asigna a Captain');
    expect(say('assign_agent', 'nil')).toBe('Quita el agente asignado');
    expect(say('assign_team', 'nil')).toBe('Quita el equipo asignado');
    expect(say('change_priority', 'nil')).toBe('Quita la prioridad');
    expect(say('change_priority', 'high')).toBe('Cambia la prioridad a alta');
  });

  it('is empty without actions and skips the unknown ones', () => {
    expect(describeIn('es', undefined)).toBe('');
    expect(describeIn('es', [])).toBe('');
    expect(
      describeIn('es', [action('unknown'), action('mute_conversation')])
    ).toBe('Silencia la conversación');
  });
});
