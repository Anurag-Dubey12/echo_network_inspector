/// Self-contained WebView page backed by the loopback demo fixture.
const liveWebPage = r'''
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>WebView traffic</title>
<style>
body { margin: 0 auto; max-width: 40rem; padding: 1.5rem; font: 1rem system-ui; }
h1 { font-size: 1.4rem; }
button { font: inherit; padding: .65rem 1rem; }
li { margin: .6rem 0; }
</style>
</head>
<body>
<h1>WebView network lab</h1>
<p>Run mock sign-in, authorization, and browser network checks. All credentials are dummy values sent to this demo server.</p>
<button id="run" disabled>Run page checks</button>
<ul id="result" aria-live="polite"></ul>
<script>
const endpoint = new URL('/ws', location.href);
endpoint.protocol = location.protocol === 'https:' ? 'wss:' : 'ws:';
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

function sendSocket() {
  return new Promise((resolve, reject) => {
    const message = JSON.stringify({event: 'echo.webview', value: 42, token: 'demo-access-token'});
    const socket = new WebSocket(endpoint);
    const timer = setTimeout(() => {
      socket.close();
      reject(Error('timed out'));
    }, 10000);
    socket.onopen = () => socket.send(message);
    socket.onmessage = (event) => {
      if (event.data !== message) return;
      clearTimeout(timer);
      resolve('echo received');
      socket.close(1000);
    };
    socket.onerror = () => {
      clearTimeout(timer);
      reject(Error('connection failed'));
    };
    socket.onclose = () => {
      clearTimeout(timer);
      reject(Error('closed before the echo'));
    };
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
    await run('WebSocket', sendSocket);
  } finally {
    button.disabled = false;
  }
};
</script>
</body>
</html>
''';
