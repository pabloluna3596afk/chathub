const SEPARATOR = ' › ';

// Actions whose sentence never changes with their parameters.
const PLAIN_ACTIONS = {
  remove_assigned_agent: 'REMOVE_ASSIGNED_AGENT',
  remove_assigned_team: 'REMOVE_ASSIGNED_TEAM',
  send_email_transcript: 'SEND_EMAIL_TRANSCRIPT',
  mute_conversation: 'MUTE_CONVERSATION',
  snooze_conversation: 'SNOOZE_CONVERSATION',
  resolve_conversation: 'RESOLVE_CONVERSATION',
  send_attachment: 'SEND_ATTACHMENT',
  send_message: 'SEND_MESSAGE',
  add_private_note: 'ADD_PRIVATE_NOTE',
  send_webhook_event: 'SEND_WEBHOOK_EVENT',
  update_contact_custom_attribute: 'UPDATE_CONTACT_CUSTOM_ATTRIBUTE',
  update_conversation_custom_attribute: 'UPDATE_CONVERSATION_CUSTOM_ATTRIBUTE',
  change_status: 'CHANGE_STATUS',
  create_internal_task: 'CREATE_INTERNAL_TASK',
};

const isNone = id => id === undefined || ['nil', '0'].includes(String(id));

const paramIds = params =>
  [params]
    .flat()
    .map(param => param?.id ?? param)
    .filter(param => param !== null && param !== undefined && param !== '');

/**
 * Tells what a macro does, in order, as one line of short sentences.
 * A label, team or agent that no longer exists leaves its sentence without a name.
 *
 * @param {Array} actions - The stored actions of the macro.
 * @param {Object} context
 * @param {Function} context.optionsFor - action name => [{ id, name }]
 * @param {Function} context.t - vue-i18n translate function.
 * @returns {string}
 */
export const describeMacroActions = (actions, { optionsFor, t }) => {
  const say = (key, ...values) => t(`MACROS.SUMMARY.${key}`, ...values);

  const namesFor = (actionName, ids) => {
    const options = optionsFor(actionName) || [];
    return ids
      .map(id => options.find(item => String(item.id) === String(id))?.name)
      .filter(Boolean);
  };

  const describeLabels = (actionName, key, ids) => {
    const names = namesFor(actionName, ids);
    if (!names.length) return say(`${key}_UNNAMED`);
    return say(key, { name: names.join(', ') }, names.length);
  };

  // Only the first value counts for these: it is the one the server applies.
  const describeSingle = (actionName, key, [id]) => {
    const [name] = namesFor(actionName, [id]);
    return name ? say(key, { name }) : say(`${key}_UNNAMED`);
  };

  const describe = ({ action_name: actionName, action_params: params }) => {
    const ids = paramIds(params);
    switch (actionName) {
      case 'add_label':
        return describeLabels(actionName, 'ADD_LABEL', ids);
      case 'remove_label':
        return describeLabels(actionName, 'REMOVE_LABEL', ids);
      case 'assign_team':
        return isNone(ids[0])
          ? say('REMOVE_ASSIGNED_TEAM')
          : describeSingle(actionName, 'ASSIGN_TEAM', ids);
      case 'assign_agent':
        if (ids[0] === 'nil') return say('REMOVE_ASSIGNED_AGENT');
        if (ids[0] === 'self') return say('ASSIGN_SELF');
        if (ids[0] === 'last_responding_agent') {
          return say('ASSIGN_LAST_RESPONDING_AGENT');
        }
        return describeSingle(actionName, 'ASSIGN_AGENT', ids);
      case 'change_priority': {
        if (ids[0] === 'nil') return say('REMOVE_PRIORITY');
        const [name] = namesFor(actionName, ids);
        return name
          ? say('CHANGE_PRIORITY', { name: name.toLocaleLowerCase() })
          : say('CHANGE_PRIORITY_UNNAMED');
      }
      default:
        return PLAIN_ACTIONS[actionName] ? say(PLAIN_ACTIONS[actionName]) : '';
    }
  };

  return (actions || []).map(describe).filter(Boolean).join(SEPARATOR);
};
