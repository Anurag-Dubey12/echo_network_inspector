(() => {
  const form = document.getElementById('demo-login');
  const dashboard = document.getElementById('dashboard');
  const orders = document.getElementById('orders');
  const status = document.getElementById('account-status');
  let accessToken;
  let refreshToken;
  let busy = false;

  async function request(path, {method = 'GET', body, token} = {}) {
    const headers = {accept: 'application/json'};
    if (body) headers['content-type'] = 'application/json';
    if (token) headers.authorization = 'Bearer ' + token;
    const response = await fetch(path, {
      method, headers, body: body && JSON.stringify(body),
      signal: AbortSignal.timeout(8000),
      credentials: 'same-origin',
    });
    if (!response.ok) throw Error('HTTP ' + response.status);
    return response.json();
  }

  async function run(label, operation) {
    if (busy) return;
    busy = true;
    status.textContent = label + '…';
    try {
      status.textContent = await operation();
      console.info(label, {result: status.textContent});
    } catch (error) {
      status.textContent = label + ' failed · ' + error.message;
      console.warn(label, {error: error.message});
    } finally {
      busy = false;
    }
  }

  form.addEventListener('submit', (event) => {
    event.preventDefault();
    if (document.getElementById('sign-in').disabled) return;
    run('Sign in', async () => {
      const fields = Object.fromEntries(new FormData(form));
      const session = await request('/auth/login', {method: 'POST', body: fields});
      const profile = await request('/auth/profile', {token: session.accessToken});
      accessToken = session.accessToken;
      refreshToken = session.refreshToken;
      document.getElementById('profile').textContent = 'Signed in as ' + profile.name;
      form.hidden = true;
      dashboard.hidden = false;
      return 'Signed in. Session cookie and bearer token are active.';
    });
  });

  document.getElementById('load-orders').onclick = () => run('Load orders', async () => {
    const response = await request('/auth/orders', {token: accessToken});
    orders.replaceChildren();
    for (const order of response.orders) {
      const row = document.createElement('li');
      row.textContent = order.reference + ' · ' + order.status;
      orders.append(row);
    }
    return 'Loaded ' + response.orders.length + ' orders';
  });

  document.getElementById('refresh-session').onclick = () => run('Refresh session', async () => {
    const session = await request('/auth/refresh', {method: 'POST', body: {refreshToken}});
    accessToken = session.accessToken;
    refreshToken = session.refreshToken;
    return 'Session refreshed';
  });

  document.getElementById('check-session').onclick = () => run('Check session cookie', () =>
    new Promise((resolve, reject) => {
      const xhr = new XMLHttpRequest();
      xhr.open('GET', '/auth/cookie');
      xhr.timeout = 8000;
      xhr.onload = () => xhr.status === 200
        ? resolve('The server accepted the HttpOnly session cookie.')
        : reject(Error('HTTP ' + xhr.status));
      xhr.onerror = () => reject(Error('Network error'));
      xhr.ontimeout = () => reject(Error('Request timed out'));
      xhr.send();
    }),
  );

  document.getElementById('expire-session').onclick = () => run('Expired token', async () => {
    await request('/auth/profile', {token: 'demo-expired-token'});
    return 'Unexpected success';
  });

  document.getElementById('sign-out').onclick = () => run('Sign out', async () => {
    await request('/auth/logout', {method: 'POST', token: accessToken});
    accessToken = refreshToken = undefined;
    orders.replaceChildren();
    dashboard.hidden = true;
    form.hidden = false;
    return 'Signed out';
  });
})();
