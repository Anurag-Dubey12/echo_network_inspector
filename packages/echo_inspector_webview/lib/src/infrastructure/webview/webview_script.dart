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

  function socketEventFields(value) {
    if (typeof value !== 'string' || value.length > 65536) return null;
    try {
      const data = JSON.parse(value);
      if (!data || typeof data !== 'object' || Array.isArray(data)) return null;
      const fields = {};
      for (const key of ['event', 'type', 'action']) {
        if (typeof data[key] !== 'string' || data[key].length > 128) continue;
        if (/^[a-zA-Z0-9][a-zA-Z0-9_.:/-]*$/.test(data[key].trim())) fields[key] = data[key];
      }
      return fields;
    } catch (_) {
      return null;
    }
  }

  function consolePreview(args) {
    if (!capturePayloads || args.length === 0) return null;
    let remaining = limit;

    // Copy bounded data properties without invoking getters on page objects.
    function copy(value, depth) {
      if (remaining-- <= 0) return null;
      if (typeof value === 'string') {
        if (value.length > remaining) return {omitted: 'Capture limit exceeded'};
        remaining -= value.length;
        return value;
      }
      if (typeof value === 'number' || typeof value === 'boolean') return value;
      if (value == null) return null;
      if (typeof value !== 'object') return {omitted: typeof value};
      if (depth >= 4) return {omitted: 'Nested value'};

      if (Array.isArray(value)) {
        const items = [];
        for (let i = 0; i < Math.min(value.length, 32) && remaining > 0; i++) {
          const property = Object.getOwnPropertyDescriptor(value, i);
          items.push(property && 'value' in property ? copy(property.value, depth + 1) : null);
        }
        return items;
      }
      const fields = Object.create(null);
      let count = 0;
      for (const key in value) {
        if (count++ >= 32 || remaining <= 0) break;
        const property = Object.getOwnPropertyDescriptor(value, key);
        if (!property || !('value' in property) || key.length > remaining) continue;
        remaining -= key.length;
        fields[key] = copy(property.value, depth + 1);
      }
      return fields;
    }

    return args.slice(0, 16).map(value => copy(value, 0));
  }

  function emit(event) {
    try {
      event.page = clipped(location.href, 2048);
      const message = JSON.stringify(event);
      function post(value) {
        if (window[channelName]?.postMessage) {
          window[channelName].postMessage(value);
        } else if (window.flutter_inappwebview?.callHandler) {
          Promise.resolve(window.flutter_inappwebview.callHandler(channelName, value))
            .catch(() => {});
        }
      }
      if (limit !== Infinity || message.length <= 20000) {
        post(message);
        return;
      }
      const messageId = id();
      for (let offset = 0, index = 0; offset < message.length; offset += 20000, index++) {
        post(JSON.stringify({
          kind: 'chunk', id: messageId, page: event.page, index,
          part: message.slice(offset, offset + 20000),
          last: offset + 20000 >= message.length,
        }));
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

  function fetchFailurePhase(error, getSignal, readingBody = false) {
    try {
      const name = error?.name;
      if (name === 'AbortError') return 'cancelled';
      if (name === 'TimeoutError') return 'error';
      const signal = getSignal();
      // Some engines lose the abort reason when copying a body stream.
      if (signal?.aborted && signal.reason?.name !== 'TimeoutError' &&
          (readingBody || Object.is(signal.reason, error))) return 'cancelled';
    } catch (_) {}
    return 'error';
  }

  // Read the inspector's branch only. Neither byte limits nor timeout cancels
  // the original body or delays the response returned to the application.
  async function readFetchPreview(reader) {
    const decoder = new TextDecoder();
    let body = '';
    let size = 0;
    let timedOut = false;
    const cancel = limit === Infinity ? null : setTimeout(() => {
      timedOut = true;
      reader.cancel().catch(() => {});
    }, 2000);
    try {
      while (true) {
        let read;
        try {
          read = await reader.read();
        } catch (error) {
          return timedOut ? {} : {failed: true, error};
        }
        const {done, value} = read;
        if (done || timedOut) break;
        size += value.byteLength;
        if (size > limit) {
          // Do not wait for cleanup on the application's branch.
          reader.cancel().catch(() => {});
          return {};
        }
        body += decoder.decode(value, {stream: true});
      }
      return timedOut ? {} : {bodyBytes: size, payload: body + decoder.decode()};
    } finally {
      if (cancel !== null) clearTimeout(cancel);
      reader.releaseLock();
    }
  }

  async function reportFetchRequest(event, request) {
    try {
      if (request) {
        // Clone before native fetch locks the original Request body.
        const result = await readFetchPreview(request.clone().body.getReader());
        event.payload = result.payload ?? null;
        event.bodyBytes = result.bodyBytes;
      }
    } catch (_) {
      // A used or unreadable Request is still reported with its metadata.
    } finally {
      emit(event);
    }
  }

  async function reportFetchResponse(response, event, started, getSignal, requestCapture) {
    try {
      const length = Number(response.headers.get('content-length'));
      if (capturePayloads && response.body && isReadable(event.contentType) && length <= limit) {
        const result = await readFetchPreview(response.clone().body.getReader());
        if (result.failed) {
          event.phase = fetchFailurePhase(result.error, getSignal, true);
          event.headersMs = event.ms;
          event.ms = performance.now() - started;
        } else {
          event.bodyBytes = result.bodyBytes;
          event.payload = result.payload;
        }
      }
    } catch (_) {
      // Response preview is best-effort and must not affect the original fetch.
    } finally {
      // The bridge uses request metadata to classify the correlated response.
      await requestCapture;
      emit(event);
    }
  }

  if (typeof window.fetch === 'function') {
    const fetch = window.fetch;
    window.fetch = function (...args) {
      const [input, init] = args;
      const request = input instanceof Request ? input : null;
      const getSignal = () => init?.signal ?? request?.signal;
      const event = {
        id: id(), kind: 'http', client: 'WebView fetch',
        url: clipped(request?.url ?? input, 2048),
        label: clipped(init?.method ?? request?.method ?? 'GET', 128),
      };
      const started = performance.now();
      const headers = captureHeaders(init?.headers ?? request?.headers);
      const body = init?.body;
      const contentType = headers['content-type'] ??
        (body instanceof URLSearchParams ? 'application/x-www-form-urlencoded' : null);
      const declaredLength = Number(headers['content-length'] ?? 0);
      const requestPreview = capturePayloads && body == null && request?.body &&
        isReadable(contentType) && declaredLength <= limit ? request : null;
      const requestCapture = reportFetchRequest(
        {...event, phase: 'request', headers, contentType, payload: captureBody(body)},
        requestPreview);
      return Reflect.apply(fetch, this, args).then(
        response => {
          reportFetchResponse(response, {...event, phase: 'response', status: response.status,
            ms: performance.now() - started, headers: captureHeaders(response.headers),
            contentType: response.headers.get('content-type')}, started, getSignal, requestCapture);
          return response;
        },
        error => {
          try {
            const result = {...event, phase: fetchFailurePhase(error, getSignal),
              ms: performance.now() - started};
            requestCapture.then(() => emit(result));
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
            emit({...event, phase: 'sent',
              socketEventFields: socketEventFields(values[0]), payload: preview(values[0])});
          }
          return result;
        };
        emit({...event, phase: 'connecting'});
        socket.addEventListener('open', () => emit({...event, phase: 'opened'}));
        socket.addEventListener('message', message =>
          emit({...event, phase: 'received',
            socketEventFields: socketEventFields(message.data), payload: preview(message.data)}));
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
      try {
        emit({id: id(), kind: 'console', phase: 'console', label: level,
          payload: consolePreview(args)});
      } catch (_) {
        // An exotic page object must not break the original console call.
      }
      return result;
    };
  }
})();
''';
