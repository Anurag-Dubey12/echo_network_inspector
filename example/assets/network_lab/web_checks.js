const button = document.getElementById('run');
const output = document.getElementById('result');

function sendXHR(path, headers = {}) {
  return new Promise((resolve, reject) => {
    const xhr = new XMLHttpRequest();
    xhr.open('GET', path);
    for (const [name, value] of Object.entries(headers)) xhr.setRequestHeader(name, value);
    xhr.timeout = 10000;
    xhr.onload = () => xhr.status === 200 ? resolve('HTTP 200') : reject(Error('HTTP ' + xhr.status));
    xhr.onerror = () => reject(Error('network error'));
    xhr.ontimeout = () => reject(Error('timed out'));
    xhr.send();
  });
}

async function run(label, operation) {
  const line = document.createElement('li');
  output.append(line);
  try {
    line.textContent = label + ' · ' + await operation();
    console.info(line.textContent);
  } catch (error) {
    line.textContent = label + ' · ' + error.message;
    console.error(line.textContent);
  }
}

async function fetchCheck(path, options = {}, expected = 200) {
  const response = await fetch(path, {...options, signal: AbortSignal.timeout(8000)});
  if (response.status !== expected) throw Error('HTTP ' + response.status);
  return response;
}

button.onclick = async () => {
  button.disabled = true;
  output.replaceChildren();
  try {
    let accessToken = 'demo-access-token';
    await run('JSON sign-in', async () => {
      const response = await fetchCheck('/auth/login', {
        method: 'POST', headers: {'content-type': 'application/json'},
        body: JSON.stringify({username: 'demo', password: 'demo-password'}),
      });
      const auth = await response.json();
      accessToken = auth.accessToken;
      console.debug(JSON.stringify({event: 'signed-in', accessToken, refreshToken: auth.refreshToken}));
      return 'HTTP 200 and session cookie set';
    });
    await run('Bearer token', async () => {
      await fetchCheck('/auth/bearer', {headers: {authorization: 'Bearer ' + accessToken}});
      return 'HTTP 200';
    });
    await run('Basic authentication', () => sendXHR('/auth/basic', {
      authorization: 'Basic ' + btoa('demo:demo-password'),
    }));
    await run('API key via XHR', () => sendXHR('/auth/api-key', {'x-api-key': 'demo-api-key'}));
    await run('Session cookie', async () => {
      await fetchCheck('/auth/cookie');
      return 'HTTP 200';
    });
    await run('Form credentials', async () => {
      await fetchCheck('/auth/form', {
        method: 'POST',
        body: new URLSearchParams({username: 'demo', password: 'demo-password'}),
      });
      return 'HTTP 200';
    });
    await run('Token in query', async () => {
      await fetchCheck('/auth/query?token=' + encodeURIComponent(accessToken));
      return 'HTTP 200';
    });
    await run('Rejected authentication', async () => {
      await fetchCheck('/auth/bearer', {headers: {authorization: 'Bearer demo-invalid'}}, 401);
      console.warn('Demo token rejected with HTTP 401');
      return 'HTTP 401 as expected';
    });
    await run('GraphQL', async () => {
      await fetchCheck('/graphql', {
        method: 'POST', headers: {'content-type': 'application/json'},
        body: JSON.stringify({query: 'query FindOrder { order { id } }'}),
      });
      return 'HTTP 200';
    });
    await run('Missing route', async () => {
      await fetchCheck('/missing', {}, 404);
      console.error('Demo route returned HTTP 404');
      return 'HTTP 404 as expected';
    });
    await run('Binary download', async () => {
      const result = await fetchCheck('/binary');
      return (await result.arrayBuffer()).byteLength + ' bytes';
    });
    await run('Event stream', async () => {
      const result = await fetchCheck('/events');
      return (await result.text()).split('event:').length - 1 + ' events';
    });
  } finally {
    button.disabled = false;
  }
};

function enableDemoChecks() {
  for (const control of document.querySelectorAll('[data-demo-check]')) {
    control.disabled = false;
  }
}

// The embedded page waits for the capture bridge before enabling requests.
if (new URLSearchParams(location.search).has('embedded')) {
  document.addEventListener('echo-demo-ready', enableDemoChecks, {once: true});
} else {
  enableDemoChecks();
}
