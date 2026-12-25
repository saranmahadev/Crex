import { createReset } from './logic.js';

const config = window.CREX_CONFIG;
const byId = (id) => document.getElementById(id);

const reset = createReset({
  hash: location.hash,
  config,
  fetch: (url, options) => fetch(url, options),
  clearAddress: () => history.replaceState(null, '', location.pathname),
});

function show() {
  for (const name of ['form', 'done', 'expired']) {
    for (const element of document.querySelectorAll(`[data-state="${name}"]`)) {
      element.hidden = name !== reset.state;
    }
  }
}

byId('form').addEventListener('submit', async (event) => {
  event.preventDefault();
  const button = byId('save');
  const error = byId('error');
  if (button.disabled) return;
  button.disabled = true;
  button.textContent = 'Saving…';
  error.hidden = true;
  const result = await reset.submit(byId('password').value, byId('repeat').value);
  button.disabled = false;
  button.textContent = 'Save password';
  if (result.error) {
    error.textContent = result.error;
    error.hidden = false;
  }
  show();
});

show();
