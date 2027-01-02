/// Browser-side hooks used by the WebView bridge.
const webViewCaptureScript = r'''
(() => {
  const origins = __ORIGINS__;
  const limit = __LIMIT__;
  const capturePayloads = __PAYLOADS__;
  const captureResources = __RESOURCES__;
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

  const maxItems = limit === Infinity ? 1000 : 32;
  const maxDepth = limit === Infinity ? 10 : 4;

  // Browsers treat %c and similar marks in the first argument as formatting.
  function formatted(args) {
    if (typeof args[0] !== 'string' || !args[0].includes('%')) return args;
    const rest = args.slice(1);
    const text = args[0].replace(/%([%csdifoOj])/g, (mark, type) => {
      if (type === '%') return '%';
      if (rest.length === 0) return mark;
      if (type === 'c') { rest.shift(); return ''; }
      // Objects stay separate so their fields can be masked.
      if (rest[0] !== null && typeof rest[0] === 'object') return mark;
      const value = rest.shift();
      if (type === 'd' || type === 'i') return String(parseInt(value, 10));
      if (type === 'f') return String(parseFloat(value));
      return String(value);
    });
    return [text, ...rest];
  }

  function describeElement(element) {
    const attributes = [...element.attributes].slice(0, 32)
      .map(item => ` ${item.name}="${item.value}"`).join('');
    return `<${element.localName}${attributes}>`;
  }

  function consolePreview(args) {
    if (!capturePayloads || args.length === 0) return null;
    let remaining = limit;
    let values = 20000;
    const parents = [];

    // Copy bounded data properties without invoking getters on page objects.
    function copy(value, depth) {
      if (remaining-- <= 0) return null;
      if (values-- <= 0) return {omitted: 'Too many values'};
      if (typeof value === 'string') {
        if (value.length > remaining) return {omitted: 'Capture limit exceeded'};
        remaining -= value.length;
        return value;
      }
      if (typeof value === 'number') return Number.isFinite(value) ? value : String(value);
      if (typeof value === 'boolean' || value === null) return value;
      if (value === undefined) return 'undefined';
      if (typeof value === 'function') return `[Function ${value.name || 'anonymous'}]`;
      if (typeof value !== 'object') return copy(String(value), depth);
      if (value instanceof Error || value instanceof DOMException) {
        const title = `${value.name}: ${value.message}`;
        const stack = String(value.stack ?? '');
        return copy(stack.includes(title) ? stack : `${title}\n${stack}`.trim(), depth);
      }
      if (value instanceof Date) return isNaN(value) ? 'Invalid Date' : value.toISOString();
      if (value instanceof RegExp) return String(value);
      if (value instanceof Element) return copy(describeElement(value), depth);
      if (value instanceof Node || value instanceof Window) {
        return Object.prototype.toString.call(value);
      }
      if (value instanceof ArrayBuffer || ArrayBuffer.isView(value)) {
        return {binaryBytes: value.byteLength};
      }
      if (parents.includes(value)) return '[Circular]';
      if (depth >= maxDepth) return {omitted: 'Nested value'};

      parents.push(value);
      try {
        if (value instanceof Map) value = Object.fromEntries([...value].slice(0, maxItems)
          .map(([key, item]) => [String(key), item]));
        if (value instanceof Set) value = [...value].slice(0, maxItems);
        if (Array.isArray(value)) {
          const items = [];
          for (let i = 0; i < Math.min(value.length, maxItems) && remaining > 0; i++) {
            const property = Object.getOwnPropertyDescriptor(value, i);
            items.push(property && 'value' in property ? copy(property.value, depth + 1) : null);
          }
          if (value.length > maxItems) items.push(`… ${value.length - maxItems} more`);
          return items;
        }
        const fields = Object.create(null);
        let count = 0;
        for (const key in value) {
          if (count++ >= maxItems || remaining <= 0) break;
          const property = Object.getOwnPropertyDescriptor(value, key);
          if (!property || !('value' in property) || key.length > remaining) continue;
          remaining -= key.length;
          fields[key] = copy(property.value, depth + 1);
        }
        return fields;
      } finally {
        parents.pop();
      }
    }

    return formatted(args).slice(0, 100).map(value => copy(value, 0));
  }

  function emitConsole(level, args) {
    try {
      emit({id: id(), kind: 'console', phase: 'console', label: level,
        payload: consolePreview(args)});
    } catch (_) {
      // An exotic page object must not break the page.
    }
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

  function formFields(form) {
    const fields = Object.create(null);
    let size = 0;
    for (const [name, value] of form) {
      const item = typeof value === 'string' ? value
        : {file: value.name, type: value.type, binaryBytes: value.size};
      size += name.length + (typeof value === 'string' ? value.length : 0);
      if (size > limit) return {omitted: 'Capture limit exceeded'};
      fields[name] = name in fields ? [].concat(fields[name], item) : item;
    }
    return fields;
  }

  function captureBody(value) {
    if (value instanceof URLSearchParams) return preview(value.toString());
    if (value instanceof FormData) return capturePayloads ? formFields(value) : null;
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

  function emitStreamEvent(url, name, data) {
    emit({id: id(), kind: 'stream', phase: 'received', label: 'SSE', url,
      details: clipped(name || 'message', 128), payload: preview(data)});
  }

  // Reads server-sent events as the page reads them. A clone would keep the
  // connection open after the page stops reading.
  function observeEventStream(response, url) {
    const body = response.body;
    if (!capturePayloads || !body) return;
    const decoder = new TextDecoder();
    let pending = '';
    const observe = chunk => {
      try {
        pending += decoder.decode(chunk, {stream: true});
        // A final CR can be the first half of a CRLF.
        const ready = pending.endsWith('\r') ? pending.slice(0, -1) : pending;
        const blocks = ready.split(/\r\n\r\n|\n\n|\r\r/);
        if (blocks.length < 2) {
          if (pending.length > limit) pending = '';
          return;
        }
        pending = blocks.pop() + pending.slice(ready.length);
        for (const block of blocks) {
          let name = '';
          const data = [];
          for (const line of block.split(/\r\n|\n|\r/)) {
            if (line.startsWith('event:')) name = line.slice(6).trim();
            if (line.startsWith('data:')) data.push(line.slice(5).replace(/^ /, ''));
          }
          if (data.length) emitStreamEvent(url, name, data.join('\n'));
        }
      } catch (_) {}
    };
    const {getReader, pipeThrough} = body;
    body.getReader = function (...args) {
      const reader = Reflect.apply(getReader, this, args);
      if (args[0]?.mode === 'byob') return reader;
      const read = reader.read;
      reader.read = function () {
        return Reflect.apply(read, this, []).then(result => {
          if (!result.done) observe(result.value);
          return result;
        });
      };
      return reader;
    };
    body.pipeThrough = function (...args) {
      const observed = Reflect.apply(pipeThrough, this, [new TransformStream({
        transform(chunk, controller) {
          observe(chunk);
          controller.enqueue(chunk);
        },
      })]);
      return observed.pipeThrough(...args);
    };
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
          try {
            const type = response.headers.get('content-type') ?? '';
            if (type.startsWith('text/event-stream')) observeEventStream(response, event.url);
          } catch (_) {}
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
          if (this.responseType === 'arraybuffer' && this.response) {
            result.payload = preview(new TextDecoder().decode(this.response));
          } else if (this.responseType === '' || this.responseType === 'text') {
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

  // Files with a row of their own, which the browser's file list repeats.
  const listedFiles = new Set();

  if (typeof window.EventSource === 'function') {
    window.EventSource = new Proxy(window.EventSource, {
      construct(target, args, newTarget) {
        const source = Reflect.construct(target, args, newTarget);
        const started = performance.now();
        listedFiles.add(source.url);
        const event = {id: id(), kind: 'http', client: 'WebView EventSource',
          label: 'GET', url: clipped(source.url, 2048)};
        const names = new Set();
        const addEventListener = source.addEventListener;
        const observe = name => {
          if (names.has(name)) return;
          names.add(name);
          Reflect.apply(addEventListener, source, [name, message => {
            if (typeof message.data === 'string') emitStreamEvent(event.url, name, message.data);
          }]);
        };
        // The browser only reports named events that have a listener.
        source.addEventListener = function (...values) {
          if (!['open', 'error'].includes(values[0])) observe(String(values[0]));
          return Reflect.apply(addEventListener, this, values);
        };
        emit({...event, phase: 'request'});
        observe('message');
        let opened = false;
        Reflect.apply(addEventListener, source, ['open', () => {
          if (opened) return;
          opened = true;
          emit({...event, phase: 'response', status: 200,
            contentType: 'text/event-stream', ms: performance.now() - started});
        }]);
        Reflect.apply(addEventListener, source, ['error', () => {
          if (opened || source.readyState !== target.CLOSED) return;
          emit({...event, phase: 'error', ms: performance.now() - started});
        }]);
        return source;
      },
    });
  }

  // The browser never shows the page an answer to these requests.
  function emitOneWay(client, method, url, contentType, payload, details) {
    const event = {id: id(), kind: 'http', client, label: clipped(method, 128),
      url: clipped(url, 2048)};
    emit({...event, phase: 'request', contentType, payload});
    emit({...event, phase: 'response', details});
  }

  if (typeof navigator.sendBeacon === 'function') {
    const sendBeacon = navigator.sendBeacon;
    navigator.sendBeacon = function (...args) {
      const queued = Reflect.apply(sendBeacon, this, args);
      try {
        emitOneWay('WebView beacon', 'POST', args[0],
          args[1] instanceof URLSearchParams ? 'application/x-www-form-urlencoded'
            : args[1]?.type || null,
          captureBody(args[1]),
          queued ? 'Queued. The browser does not show the response.'
            : 'The browser refused to queue this.');
      } catch (_) {}
      return queued;
    };
  }

  // Building a FormData here would run the page's own formdata listeners.
  function enteredFields(form) {
    if (!capturePayloads) return null;
    const fields = [];
    for (const field of form.elements) {
      if (!field.name || field.disabled || field.localName === 'button') continue;
      if (['submit', 'image', 'reset', 'button'].includes(field.type)) continue;
      if (['checkbox', 'radio'].includes(field.type) && !field.checked) continue;
      if (field.type === 'file') {
        for (const file of field.files) fields.push([field.name, file]);
      } else if (field.type === 'select-multiple') {
        for (const option of field.selectedOptions) fields.push([field.name, option.value]);
      } else {
        fields.push([field.name, String(field.value ?? '')]);
      }
    }
    return formFields(fields);
  }

  function reportForm(form, submitter) {
    try {
      const method = (submitter?.getAttribute('formmethod') ?? form.getAttribute('method') ?? '');
      if (method.toLowerCase() !== 'post') return;
      emitOneWay('WebView form', 'POST',
        submitter?.getAttribute('formaction') ?? form.getAttribute('action') ?? location.href,
        null, enteredFields(form), 'The response opens as a page.');
    } catch (_) {}
  }
  // Runs after the page's own listeners, which can cancel the submission.
  window.addEventListener('submit', event => {
    if (!event.defaultPrevented) reportForm(event.target, event.submitter);
  });
  const submitForm = HTMLFormElement.prototype.submit;
  HTMLFormElement.prototype.submit = function (...args) {
    reportForm(this);
    return Reflect.apply(submitForm, this, args);
  };

  const timers = new Map();
  const counters = new Map();
  const elapsed = name => `${name}: ${(performance.now() - timers.get(name)).toFixed(1)} ms`;
  const consoleMethods = {
    debug: args => ['debug', args],
    log: args => ['log', args],
    info: args => ['info', args],
    warn: args => ['warn', args],
    error: args => ['error', args],
    dir: args => ['log', args.slice(0, 1)],
    dirxml: args => ['log', args],
    table: args => ['log', args.slice(0, 1)],
    group: args => ['log', args],
    groupCollapsed: args => ['log', args],
    trace: args => ['log', ['Trace:', ...args, '\n' + String(new Error().stack)
      // Skip the two lines that belong to this script.
      .split('\n').filter(line => !/^Error/.test(line)).slice(2).join('\n')]],
    assert: args => args[0] ? null : ['error', ['Assertion failed:', ...args.slice(1)]],
    count: ([name = 'default']) => {
      counters.set(name, (counters.get(name) ?? 0) + 1);
      return ['log', [`${name}: ${counters.get(name)}`]];
    },
    countReset: ([name = 'default']) => void counters.delete(name),
    time: ([name = 'default']) => void (timers.has(name) || timers.set(name, performance.now())),
    timeLog: ([name = 'default', ...rest]) =>
      timers.has(name) ? ['log', [elapsed(name), ...rest]] : null,
    timeEnd: ([name = 'default']) => {
      if (!timers.has(name)) return null;
      const text = elapsed(name);
      timers.delete(name);
      return ['log', [text]];
    },
  };
  for (const [name, describe] of Object.entries(consoleMethods)) {
    const original = console[name];
    if (typeof original !== 'function') continue;
    console[name] = function (...args) {
      const result = Reflect.apply(original, this, args);
      try {
        const entry = describe(args);
        if (entry) emitConsole(...entry);
      } catch (_) {}
      return result;
    };
  }

  // Problems that the browser reports without calling console.error.
  window.addEventListener('error', event => {
    try {
      const element = event.target;
      if (element instanceof Element) {
        const url = element.currentSrc || element.src || element.href;
        if (!url || typeof url !== 'string') return;
        listedFiles.add(url);
        emit({id: id(), kind: 'http', phase: 'error', label: 'GET',
          client: 'WebView ' + element.localName, url: clipped(url, 2048),
          details: 'The page could not load this file.'});
        return;
      }
      const place = event.filename ? ` (${event.filename}:${event.lineno}:${event.colno})` : '';
      emitConsole('error', event.error instanceof Error
        ? ['Uncaught', event.error] : [event.message + place]);
    } catch (_) {}
  }, true);
  window.addEventListener('unhandledrejection', event =>
    emitConsole('error', ['Uncaught (in promise)', event.reason]));
  document.addEventListener('securitypolicyviolation', event =>
    emitConsole('error', [`Blocked by the page's security policy (${event.effectiveDirective}):`,
      event.blockedURI]));

  // Single-page apps change the address without loading a page.
  let address = location.href;
  const reportAddress = () => {
    if (location.href === address) return;
    address = location.href;
    emitConsole('info', ['Page changed to ' + location.pathname + location.hash]);
  };
  for (const name of ['pushState', 'replaceState']) {
    const original = history[name];
    history[name] = function (...args) {
      const result = Reflect.apply(original, this, args);
      try { reportAddress(); } catch (_) {}
      return result;
    };
  }
  window.addEventListener('popstate', reportAddress);
  window.addEventListener('hashchange', reportAddress);

  function reportTiming(entry, client, label, details) {
    emit({id: id(), kind: 'http', phase: 'response', client, label,
      url: clipped(entry.name, 2048), status: entry.responseStatus || undefined,
      ms: entry.responseEnd - entry.startTime,
      bodyBytes: entry.decodedBodySize || undefined, details});
  }

  function reportPage() {
    const entry = performance.getEntriesByType('navigation')[0];
    if (!entry) return;
    reportTiming(entry, 'WebView page', 'GET',
      `Page ready after ${Math.round(entry.loadEventStart || entry.domContentLoadedEventStart)} ms`);
  }
  if (document.readyState === 'complete') reportPage();
  else window.addEventListener('load', () => reportPage(), {once: true});

  const isCall = entry => ['fetch', 'xmlhttprequest', 'beacon'].includes(entry.initiatorType);
  try {
    // Calls finished before this script ran left only their address and timing.
    for (const entry of performance.getEntriesByType('resource')) {
      if (isCall(entry)) reportTiming(entry, 'WebView', 'HTTP',
        'Sent before ECHO was ready, so the method, headers, and body are unknown.');
      else if (!captureResources && entry.responseStatus >= 400) {
        reportTiming(entry, 'WebView ' + entry.initiatorType, 'GET');
      }
    }
    if (captureResources) {
      new PerformanceObserver(list => {
        // A failed file also has an entry. Its error event comes first.
        setTimeout(() => {
          for (const entry of list.getEntries()) {
            if (!isCall(entry) && !listedFiles.has(entry.name)) {
              reportTiming(entry, 'WebView ' + entry.initiatorType, 'GET');
            }
          }
        }, 100);
      }).observe({type: 'resource', buffered: true});
    }
  } catch (_) {}
})();
''';
