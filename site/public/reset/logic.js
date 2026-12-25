// What the reset page does, kept apart from the page so it can be tested.

const weak = 'Use 8 or more characters, with a letter and a number.';

function check(password, repeat) {
  if (password.length < 8 || !/[A-Za-z]/.test(password) || !/[0-9]/.test(password)) {
    return weak;
  }
  return password === repeat ? null : 'The passwords do not match.';
}

function messageFor(status, code) {
  if (code === 'same_password') return 'Choose a password different from your old one.';
  if (code === 'weak_password') return 'Choose a stronger password.';
  if (status === 429) return 'Too many attempts. Wait a minute and try again.';
  return 'Something went wrong. Try again.';
}

/**
 * `hash` is the part of the reset link after `#`. `state` is one of
 * `form`, `done` or `expired`.
 */
export function createReset({ hash, config, fetch, clearAddress }) {
  const params = new URLSearchParams(hash.replace(/^#/, ''));
  clearAddress();
  let token = params.get('type') === 'recovery' ? params.get('access_token') : null;
  let busy = false;

  const call = (path, method, body) =>
    fetch(`${config.url}/auth/v1/${path}`, {
      method,
      headers: {
        apikey: config.key,
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body,
    });

  const reset = {
    state: token ? 'form' : 'expired',

    async submit(password, repeat) {
      if (busy || reset.state !== 'form') return { ignored: true };
      const invalid = check(password, repeat);
      if (invalid) return { error: invalid };
      busy = true;
      try {
        const response = await call('user', 'PUT', JSON.stringify({ password }));
        if (response.status === 401 || response.status === 403) {
          reset.state = 'expired';
          return {};
        }
        if (!response.ok) {
          const body = await response.json().catch(() => ({}));
          return { error: messageFor(response.status, body.error_code) };
        }
        // The password is saved even if signing out fails.
        await call('logout?scope=global', 'POST').catch(() => {});
        token = null;
        reset.state = 'done';
        return {};
      } catch {
        return { error: 'No connection. Check your network and try again.' };
      } finally {
        busy = false;
      }
    },
  };
  return reset;
}
