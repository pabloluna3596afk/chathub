import { clearConnectionStatus, connectionStatus } from './connectionStatus';

const API = '/shopify/embedded_notices';
const element = id => document.getElementById(id);
const text = (id, value) => {
  if (element(id)) element(id).textContent = value;
};
const visible = (id, show) => {
  if (element(id)) {
    element(id).hidden = !show;
    element(id).classList.toggle('hidden', !show);
  }
};
const disabled = (id, value) => {
  if (element(id)) element(id).disabled = value;
};
const option = (label, value) => {
  const node = document.createElement('s-option');
  node.setAttribute('value', value);
  node.textContent = label;
  return node;
};
const component = (tag, attributes, content) => {
  const node = document.createElement(tag);
  Object.entries(attributes || {}).forEach(([key, value]) =>
    node.setAttribute(key, value)
  );
  if (content !== undefined) node.textContent = content;
  return node;
};

export function templateBody(template) {
  return template?.components.find(item => item.type === 'BODY')?.text || '';
}

export function notificationConfig(settings, root = document) {
  const enabled = root.getElementById('notices-enabled').checked;
  const inbox = settings.inboxes.find(
    item => String(item.id) === root.getElementById('notice-inbox').value
  );
  if (!inbox) return { enabled: false };
  const events = {};
  Object.keys(settings.labels).forEach(event => {
    if (!root.getElementById(`enabled-${event}`).checked) return;
    const value = root.getElementById(`template-${event}`).value;
    if (value === '') return;
    const template = inbox.templates[Number(value)];
    const body = {};
    root.querySelectorAll(`#mapping-${event} s-select`).forEach(select => {
      body[select.dataset.variable] = select.value;
    });
    events[event] = { name: template.name, language: template.language, body };
  });
  return { enabled, inbox_id: inbox.id, events };
}

export function startShopifyHome({
  home: copy,
  embedded: ui,
  frontend_url: frontendUrl,
  page,
  notices_enabled: noticesEnabled,
}) {
  let settings;
  let testInput;
  let refreshing = false;
  let leftPage = document.visibilityState === 'hidden';
  let connecting = false;
  const on = (id, event, callback) =>
    element(id)?.addEventListener(event, callback);
  const selectedInbox = () =>
    settings.inboxes.find(
      inbox => String(inbox.id) === element('notice-inbox').value
    );
  const clearTest = () => {
    testInput = undefined;
    visible('confirm-test', false);
  };
  const error = message => {
    text('error-message', message);
    visible('request-error', Boolean(message));
  };
  async function request(path, method, body, sessionToken) {
    const token = sessionToken || (await window.shopify.idToken());
    const response = await fetch(path, {
      method: method || 'GET',
      credentials: 'omit',
      headers: {
        Authorization: `Bearer ${token}`,
        Accept: 'application/json',
        'Content-Type': 'application/json',
      },
      body: body ? JSON.stringify(body) : undefined,
    });
    if (!response.ok) {
      const data = await response.json().catch(() => ({}));
      throw new Error(data.error || copy.session_error);
    }
    return response.status === 204 ? null : response.json();
  }
  function renderMappings(event, template, existing = {}) {
    const container = element(`mapping-${event}`);
    container.replaceChildren();
    const keys = [
      ...new Set(
        [...templateBody(template).matchAll(/\{\{(\w+)\}\}/g)].map(
          match => match[1]
        )
      ),
    ];
    keys.forEach(key => {
      const select = component('s-select', {
        label: copy.mapping.replace('%{key}', key),
        'data-variable': key,
      });
      Object.entries(copy.fields).forEach(([field, label]) =>
        select.append(option(label, field))
      );
      select.value = existing[key] || 'name';
      container.append(select);
    });
    text(`preview-${event}`, templateBody(template) || ui.no_preview);
    text(`approval-${event}`, template ? ui.approved : ui.no_selection);
  }
  function renderEvents() {
    clearTest();
    const container = element('notice-events');
    container.replaceChildren();
    const templates = selectedInbox()?.templates || [];
    Object.entries(copy.event_labels).forEach(([event, label]) => {
      const section = component('s-stack', { gap: 'base' });
      const toggle = component('s-checkbox', { id: `enabled-${event}`, label });
      const select = component('s-select', {
        id: `template-${event}`,
        label: ui.template,
      });
      select.append(option(copy.no_template, ''));
      templates.forEach((template, index) =>
        select.append(
          option(`${template.name} (${template.language})`, String(index))
        )
      );
      const mapping = component('s-stack', {
        id: `mapping-${event}`,
        gap: 'base',
      });
      const badge = component('s-badge', { id: `approval-${event}` });
      const preview = component('s-box', {
        padding: 'base',
        background: 'subdued',
        borderRadius: 'large',
      });
      preview.append(
        component('s-text', { color: 'subdued' }, ui.preview_label)
      );
      preview.append(component('s-paragraph', { id: `preview-${event}` }));
      section.append(toggle, select, badge, mapping, preview);
      container.append(section, component('s-divider'));
      const existing = settings.config.events?.[event];
      const index = templates.findIndex(
        template =>
          template.name === existing?.name &&
          template.language === existing?.language
      );
      toggle.checked = Boolean(existing);
      toggle.disabled = templates.length === 0;
      select.value = index >= 0 ? String(index) : '';
      select.disabled = !toggle.checked;
      renderMappings(event, templates[index], existing?.body);
      toggle.addEventListener('change', () => {
        select.disabled = !toggle.checked;
        clearTest();
      });
      select.addEventListener('change', () => {
        renderMappings(
          event,
          select.value === '' ? null : templates[Number(select.value)]
        );
        clearTest();
      });
    });
  }
  async function loadHistory() {
    const rows = await request(`${API}/deliveries`);
    const history = element('notice-history');
    history.replaceChildren();
    if (!rows.length)
      history.append(component('s-paragraph', {}, copy.no_deliveries));
    rows.forEach(row => {
      const label = ui.delivery_status[row.status] || row.status;
      history.append(
        component(
          's-paragraph',
          {},
          `${copy.event_labels[row.event] || row.event}: ${label}${row.reason ? ` (${row.reason})` : ''}`
        )
      );
    });
  }
  async function loadNotices() {
    settings = await request(API);
    settings.labels = copy.event_labels;
    text(
      'notice-summary',
      settings.config.enabled
        ? ui.active.replace(
            '%{count}',
            Object.keys(settings.config.events).length
          )
        : ui.paused
    );
    if (page !== 'notices') return;
    element('notices-enabled').checked = settings.config.enabled;
    const select = element('notice-inbox');
    select.replaceChildren(option(copy.select_inbox, ''));
    settings.inboxes.forEach(inbox =>
      select.append(option(inbox.name, String(inbox.id)))
    );
    select.value = settings.config.inbox_id
      ? String(settings.config.inbox_id)
      : '';
    text('inbox-empty', settings.inboxes.length ? '' : copy.no_inboxes);
    renderEvents();
    await loadHistory();
  }
  async function refreshStatus(useCached = false) {
    if (refreshing) return;
    refreshing = true;
    error('');
    disabled('connect-account', true);
    disabled('disconnect', true);
    element('connection-banner').setAttribute('heading', ui.connection);
    try {
      const data = await connectionStatus(
        token => request('/shopify/home/status', 'GET', undefined, token),
        useCached
      );
      let statusCopy = copy.ready.replace('%{shop}', data.shop);
      if (data.connected) statusCopy = copy.admin_required;
      if (data.authorized) statusCopy = ui.connected;
      text('connection-status', statusCopy);
      text('store-name', data.shop);
      text(
        'connection-badge',
        data.authorized ? ui.connected : ui.not_connected
      );
      text(
        'account-name',
        data.authorized
          ? copy.linked_account.replace('%{name}', data.account.name)
          : ui.no_account
      );
      if (!data.authorized) text('notice-summary', ui.no_account);
      element('connection-badge').setAttribute(
        'tone',
        data.authorized ? 'success' : 'warning'
      );
      visible('connection-banner', !data.authorized);
      visible('open-chathub', data.authorized);
      ['notices-section', 'test-section', 'history-section'].forEach(id =>
        visible(id, data.authorized)
      );
      element('connection-banner').setAttribute(
        'tone',
        data.authorized ? 'success' : 'warning'
      );
      visible('connect-account', !data.authorized);
      if (data.authorized) {
        const url = `${frontendUrl}/app/accounts/${data.account.id}/dashboard`;
        element('open-chathub').setAttribute('href', url);
        disabled('disconnect', false);
        if (noticesEnabled && (page === 'home' || page === 'notices')) {
          await loadNotices();
        }
      }
    } catch (failure) {
      clearConnectionStatus();
      visible('open-chathub', false);
      visible('connection-banner', true);
      visible('connect-account', true);
      ['notices-section', 'test-section', 'history-section'].forEach(id =>
        visible(id, false)
      );
      text('account-name', '');
      text('store-name', '');
      text('connection-status', copy.session_error);
      text('connection-badge', ui.not_connected);
      element('connection-badge').setAttribute('tone', 'critical');
      text('notice-summary', ui.unavailable);
      element('connection-banner').setAttribute('tone', 'critical');
      error(failure.message);
    } finally {
      disabled('connect-account', false);
      element('connect-account')?.removeAttribute('loading');
      connecting = false;
      refreshing = false;
    }
  }
  on('connect-account', 'click', async () => {
    if (connecting) return;
    connecting = true;
    disabled('connect-account', true);
    element('connect-account')?.setAttribute('loading', '');
    error('');
    text('connection-status', copy.preparing);
    try {
      const data = await request('/shopify/home/link', 'POST', {
        locale: document.documentElement.lang,
      });
      // Shopify asks apps not to use pop-ups for essential steps: ChatHub
      // opens in this same tab (App Bridge: window.open with _top).
      leftPage = true;
      window.open(data.link_url, '_top');
      text('connection-status', copy.authorization_opened);
    } catch (failure) {
      error(failure.message);
      element('connect-account')?.removeAttribute('loading');
      disabled('connect-account', false);
      connecting = false;
    }
  });
  on('confirm-disconnect', 'click', async () => {
    disabled('confirm-disconnect', true);
    try {
      await request('/shopify/home/disconnect', 'DELETE', { confirmed: true });
      clearConnectionStatus();
      element('disconnect-modal').hideOverlay();
      text('disconnect-result', ui.disconnected);
      window.shopify.toast.show(ui.disconnected);
      await refreshStatus();
    } catch (failure) {
      error(failure.message);
    } finally {
      disabled('confirm-disconnect', false);
    }
  });
  on('notice-inbox', 'change', renderEvents);
  on('notices-section', 'change', clearTest);
  on('save-notices', 'click', async () => {
    disabled('save-notices', true);
    text('notice-result', '');
    error('');
    try {
      if (element('notices-enabled').checked && !selectedInbox())
        throw new Error(copy.select_inbox);
      const config = notificationConfig(settings);
      await request(API, 'PATCH', { config });
      settings.config = config;
      text('notice-result', copy.saved);
      clearTest();
      window.shopify.toast.show(copy.saved);
    } catch (failure) {
      error(failure.message);
    } finally {
      disabled('save-notices', false);
    }
  });
  if (page === 'notices') {
    Object.entries(copy.event_labels).forEach(([event, label]) =>
      element('test-event').append(option(label, event))
    );
    Object.entries(copy.fields).forEach(([field, label]) =>
      element('test-values').append(
        component('s-text-field', { id: `value-${field}`, label })
      )
    );
    on('test-section', 'input', clearTest);
    on('test-section', 'change', clearTest);
    on('preview-test', 'click', async () => {
      disabled('preview-test', true);
      clearTest();
      text('test-result', '');
      try {
        const values = {};
        Object.keys(copy.fields).forEach(field => {
          values[field] = element(`value-${field}`).value || '';
        });
        const input = {
          customer_id: element('test-customer').value,
          event: element('test-event').value,
          values,
          confirmed: false,
          request_id: crypto.randomUUID(),
        };
        const result = await request(`${API}/test`, 'POST', { test: input });
        testInput = {
          ...input,
          confirmed: true,
          preview_digest: result.preview_digest,
        };
        text(
          'test-recipient',
          copy.recipient
            .replace('%{name}', result.contact.name)
            .replace('%{phone}', result.contact.phone_number)
        );
        text('test-content', result.content);
        visible('confirm-test', true);
      } catch (failure) {
        text('test-result', failure.message);
      } finally {
        disabled('preview-test', false);
      }
    });
    on('confirm-test', 'click', async () => {
      disabled('confirm-test', true);
      try {
        await request(`${API}/test`, 'POST', { test: testInput });
        text('test-result', copy.test_queued);
        clearTest();
        await loadHistory();
      } catch (failure) {
        text('test-result', failure.message);
      } finally {
        disabled('confirm-test', false);
      }
    });
  }
  const refreshOnReturn = () => {
    if (leftPage && document.visibilityState === 'visible') {
      leftPage = false;
      refreshStatus();
    }
  };
  const markAway = () => {
    leftPage = true;
  };
  const visibilityChanged = () => {
    if (document.visibilityState === 'hidden') markAway();
    else refreshOnReturn();
  };
  return refreshStatus(true).then(() => {
    window.addEventListener('blur', markAway);
    window.addEventListener('focus', refreshOnReturn);
    document.addEventListener('visibilitychange', visibilityChanged);
    return () => {
      window.removeEventListener('blur', markAway);
      window.removeEventListener('focus', refreshOnReturn);
      document.removeEventListener('visibilitychange', visibilityChanged);
    };
  });
}
