export const displayVariableName = name => {
  const text = name.replace(/[_.]/g, ' ');
  return text.charAt(0).toLocaleUpperCase() + text.slice(1);
};

export const variableLabel = (binding, t, te) => {
  if (binding.reference?.kind === 'custom_attribute') return binding.label;
  const pathKey = `VARIABLES.LABELS.${binding.reference?.path}`;
  const aliasKey = `VARIABLE_PICKER.LABELS.${binding.name}`;
  if (te(aliasKey)) return t(aliasKey);
  return te(pathKey) ? t(pathKey) : binding.label;
};

const normalized = expression => expression.slice(2, -2).trim();
export const bindingForExpression = (expression, bindings) => {
  const key = normalized(expression);
  return bindings.find(
    binding =>
      (binding.expression && normalized(binding.expression) === key) ||
      binding.legacyPaths?.includes(key)
  );
};

export const variableNodeView =
  ({ bindings, t, te, removable, disabled, ready = true }) =>
  (initialNode, view, getPos) => {
    let node = initialNode;
    const dom = document.createElement('span');
    dom.contentEditable = 'false';
    dom.dataset.variableChip = '';
    dom.setAttribute('role', removable ? 'group' : 'img');
    const binding = bindingForExpression(node.attrs.expression, bindings);
    const unknown = ready && !binding;
    const expression = normalized(node.attrs.expression);
    const knownLabel = `VARIABLES.LABELS.${expression}`;
    let name = ready
      ? t('VARIABLE_PICKER.UNKNOWN')
      : t('VARIABLE_PICKER.LOADING');
    if (te(knownLabel)) name = t(knownLabel);
    if (binding) name = variableLabel(binding, t, te);
    dom.className = `inline-flex max-w-full items-baseline gap-1 rounded align-baseline text-[length:inherit] leading-[inherit] ${removable ? 'px-1' : 'px-0'} ${
      unknown ? 'bg-n-amber-3 text-n-amber-12' : 'bg-n-blue-3 text-n-blue-11'
    }`;
    dom.setAttribute(
      'aria-label',
      `${t('VARIABLES.DATA_LABEL', { name })}${unknown ? `. ${t('VARIABLE_PICKER.UNKNOWN')}` : ''}`
    );
    const label = document.createElement('span');
    label.className = 'min-w-0 truncate';
    label.textContent = name;
    label.setAttribute('aria-hidden', 'true');
    dom.append(label);
    if (removable && !disabled) {
      const remove = document.createElement('button');
      remove.type = 'button';
      remove.className =
        'relative inline-flex !h-5 !min-h-0 shrink-0 items-center rounded !p-0 !leading-5 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand before:absolute before:-inset-2.5';
      remove.setAttribute('aria-label', t('VARIABLES.REMOVE_DATA', { name }));
      remove.textContent = '×';
      remove.addEventListener('mousedown', event => event.preventDefault());
      remove.addEventListener('click', () => {
        const position = getPos();
        view.dispatch(view.state.tr.delete(position, position + node.nodeSize));
        view.focus();
      });
      dom.append(remove);
    }
    return {
      dom,
      update: nextNode => {
        if (
          nextNode.type !== node.type ||
          nextNode.attrs.expression !== node.attrs.expression
        )
          return false;
        node = nextNode;
        return true;
      },
      stopEvent: event => event.target.closest('button') !== null,
      ignoreMutation: () => true,
    };
  };
