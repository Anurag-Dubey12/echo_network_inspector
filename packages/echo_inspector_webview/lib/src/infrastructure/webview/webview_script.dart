/// Browser-side hooks used by the WebView bridge.
const webViewCaptureScript = r'''
(() => {
  const origins = __ORIGINS__;
  const limit = __LIMIT__;
  const capturePayloads = __PAYLOADS__;
  if (!origins.includes(location.origin) || window.__echoNetworkInspector) return;
  window.__echoNetworkInspector = true;
  const channelName = 'EchoNetworkInspector';
  const prefix = Date.now().toString(36) + '-' + Math.random().toString(36).slice(2);
  let nextId = 0;
  const id = () => prefix + '-' + ++nextId;
  const clipped = (value, size) => String(value ?? '').slice(0, size);
  function preview(value) {
    if (!capturePayloads) return null;
    if (typeof value === 'string') {
      return value.length <= limit ? value : { omitted: 'Capture limit exceeded' };
    }
    if (value instanceof Blob) return { binaryBytes: value.size };
    if (value instanceof ArrayBuffer || ArrayBuffer.isView(value)) {
      return { binaryBytes: value.byteLength };
    }
    if (typeof value === 'number' || typeof value === 'boolean') return value;
    if (value == null) return null;
    return { omitted: 'Object payload' };
  }

  function emit(event) {
    try {
      event.page = clipped(location.href, 2048);
      const message = JSON.stringify(event);
      if (window[channelName]?.postMessage) {
        window[channelName].postMessage(message);
      } else if (window.flutter_inappwebview?.callHandler) {
        Promise.resolve(window.flutter_inappwebview.callHandler(channelName, message))
          .catch(() => {});
      }
    } catch (_) {}
  }

  function captureHeaders(value) {
    const headers = Object.create(null);
    try {
      let count = 0;
      for (const [name, item] of new Headers(value)) {
        if (count++ >= 64) break;
        headers[clipped(name, 128)] = clipped(item, 512);
      }
    } catch (_) {}
    return headers;
  }

  function captureBody(value) {
    if (value instanceof URLSearchParams) return preview(value.toString());
    return preview(value);
  }

  function isReadable(contentType) {
    const mime = (contentType ?? '').split(';')[0].trim().toLowerCase();
    return mime !== 'text/event-stream' && (mime.startsWith('text/') ||
      mime.includes('json') || mime.includes('xml') ||
      mime === 'application/x-www-form-urlencoded');
  }

  async function reportFetchResponse(response, event) {
    try {
      const length = Number(response.headers.get('content-length'));
      if (capturePayloads && response.body && isReadable(event.contentType) && length <= limit) {
        const reader = response.clone().body.getReader();
        const decoder = new TextDecoder();
        let body = '';
        let size = 0;
        let timedOut = false;
        const cancel = setTimeout(() => {
          timedOut = true;
          reader.cancel().catch(() => {});
        }, 2000);
        try {
          while (true) {
            const {done, value} = await reader.read();
            if (done) break;
            size += value.byteLength;
            if (size > limit) {
              // Cancel the inspector branch without waiting for the app's branch.
              reader.cancel().catch(() => {});
              return;
            }
            body += decoder.decode(value, {stream: true});
          }
          if (!timedOut) {
            event.bodyBytes = size;
            event.payload = body + decoder.decode();
          }
        } finally {
          clearTimeout(cancel);
          reader.releaseLock();
        }
      }
    } catch (_) {
      // Response preview is best-effort and must not affect the original fetch.
    } finally {
      emit(event);
    }
  }

  if (typeof window.fetch === 'function') {
    const fetch = window.fetch;
    window.fetch = function (...args) {
      const [input, init] = args;
      const request = input instanceof Request ? input : null;
      const event = {
        id: id(), kind: 'http', client: 'WebView fetch',
        url: clipped(request?.url ?? input, 2048),
        label: clipped(init?.method ?? request?.method ?? 'GET', 128),
      };
      const started = performance.now();
      const headers = captureHeaders(init?.headers ?? request?.headers);
      const body = init?.body;
      emit({...event, phase: 'request', headers,
        contentType: headers['content-type'] ??
          (body instanceof URLSearchParams ? 'application/x-www-form-urlencoded' : null),
        payload: captureBody(body)});
      return Reflect.apply(fetch, this, args).then(
        response => {
          reportFetchResponse(response, {...event, phase: 'response', status: response.status,
            ms: performance.now() - started, headers: captureHeaders(response.headers),
            contentType: response.headers.get('content-type')});
          return response;
        },
        error => {
          try {
            const name = error?.name;
            const signal = name === 'AbortError' || name === 'TimeoutError'
              ? null : init?.signal ?? request?.signal;
            const cancelled = name === 'AbortError' ||
              (signal?.aborted && Object.is(signal.reason, error));
            emit({...event, phase: cancelled ? 'cancelled' : 'error',
              ms: performance.now() - started});
          } finally {
            throw error;
          }
        },
      );
    };
  }

  const xhr = XMLHttpRequest.prototype;
  const open = xhr.open;
  const send = xhr.send;
  const setRequestHeader = xhr.setRequestHeader;
  const requests = new WeakMap();
  xhr.open = function (...args) {
    const result = Reflect.apply(open, this, args);
    requests.set(this, {kind: 'http', client: 'WebView XHR',
      label: clipped(args[0], 128), url: clipped(args[1], 2048),
      headers: new Headers()});
    return result;
  };
  xhr.setRequestHeader = function (...args) {
    const result = Reflect.apply(setRequestHeader, this, args);
    try { requests.get(this)?.headers.append(args[0], args[1]); } catch (_) {}
    return result;
  };
  xhr.send = function (...args) {
    const event = requests.get(this);
    if (!event) return Reflect.apply(send, this, args);
    const {headers, ...metadata} = event;
    const current = {...metadata, id: id()};
    const started = performance.now();
    const complete = () => {
      const status = this.status;
      const result = {...current, phase: status ? 'response' : 'error', status,
        ms: performance.now() - started};
      try {
        const headers = Object.create(null);
        for (const line of this.getAllResponseHeaders().split('\r\n').slice(0, 64)) {
          const separator = line.indexOf(':');
          if (separator > 0) {
            headers[clipped(line.slice(0, separator), 128)] =
              clipped(line.slice(separator + 1).trim(), 512);
          }
        }
        result.headers = headers;
        result.contentType = headers['content-type'];
        if (capturePayloads && isReadable(result.contentType)) {
          if (this.responseType === '' || this.responseType === 'text') {
            result.payload = preview(this.responseText);
          } else if (this.responseType === 'json') {
            result.payload = preview(JSON.stringify(this.response));
          }
        }
      } catch (_) {}
      emit(result);
    };
    this.addEventListener('loadend', complete, {once: true});
    emit({...current, phase: 'request', headers: captureHeaders(headers),
      contentType: headers.get('content-type') ??
        (args[0] instanceof URLSearchParams ? 'application/x-www-form-urlencoded' : null),
      payload: captureBody(args[0])});
    try {
      return Reflect.apply(send, this, args);
    } catch (error) {
      this.removeEventListener('loadend', complete);
      emit({...current, phase: 'error', ms: performance.now() - started});
      throw error;
    }
  };

  if (typeof window.WebSocket === 'function') {
    window.WebSocket = new Proxy(window.WebSocket, {
      construct(target, args, newTarget) {
        const socket = Reflect.construct(target, args, newTarget);
        const event = {id: id(), kind: 'socket', label: 'WebSocket',
          url: clipped(socket.url, 2048)};
        const sendMessage = socket.send;
        socket.send = function (...values) {
          const result = Reflect.apply(sendMessage, this, values);
          if (this === socket && socket.readyState === WebSocket.OPEN) {
            emit({...event, phase: 'sent', payload: preview(values[0])});
          }
          return result;
        };
        emit({...event, phase: 'connecting'});
        socket.addEventListener('open', () => emit({...event, phase: 'opened'}));
        socket.addEventListener('message', message =>
          emit({...event, phase: 'received', payload: preview(message.data)}));
        socket.addEventListener('error', () => emit({...event, phase: 'error'}));
        socket.addEventListener('close', close =>
          emit({...event, phase: 'closed', code: close.code}));
        return socket;
      },
    });
  }

  for (const level of ['debug', 'log', 'info', 'warn', 'error']) {
    const original = console[level];
    if (typeof original !== 'function') continue;
    console[level] = function (...args) {
      const result = Reflect.apply(original, this, args);
      emit({id: id(), kind: 'console', phase: 'console', label: level,
        payload: preview(args[0])});
      return result;
    };
  }
})();
''';
