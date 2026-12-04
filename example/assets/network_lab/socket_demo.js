(() => {
  const eventField = document.getElementById('event-name');
  const sendButton = document.getElementById('send-event');
  const randomButton = document.getElementById('random-events');
  const output = document.getElementById('socket-result');
  const eventPattern = /^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$/;
  const eventTypes = ['order.updated', 'chat.message', 'stock.changed', 'presence.joined'];

  function randomEvent() {
    const type = eventTypes[Math.floor(Math.random() * eventTypes.length)];
    return type + '.' + Math.random().toString(36).slice(2, 7);
  }

  function show(message) {
    const row = document.createElement('li');
    row.textContent = message;
    output.append(row);
  }

  function exchange(names) {
    const endpoint = new URL('/ws/events', location.href);
    endpoint.protocol = location.protocol === 'https:' ? 'wss:' : 'ws:';
    const socket = new WebSocket(endpoint);
    const messages = names.map((name, index) => ({
      id: index + 1,
      event: name,
      data: {value: Math.floor(Math.random() * 100), token: 'demo-socket-token'},
    }));
    const pending = new Map(messages.map(({id, event}) => [id, 'server.' + event]));

    return new Promise((resolve, reject) => {
      const timeout = setTimeout(() => finish(Error('Timed out waiting for replies')), 8000);

      let finished = false;

      function finish(error) {
        if (finished) return;
        finished = true;
        clearTimeout(timeout);
        if (socket.readyState < WebSocket.CLOSING) socket.close();
        if (error) reject(error);
        else resolve();
      }

      socket.addEventListener('open', () => {
        for (const message of messages) {
          socket.send(JSON.stringify(message));
          show('Sent · ' + message.event);
          console.info('Socket sent', {event: message.event, id: message.id});
        }
      });

      socket.addEventListener('message', (message) => {
        let reply;
        try {
          reply = JSON.parse(message.data);
        } catch (_) {
          finish(Error('Invalid JSON reply'));
          return;
        }
        show('Received · ' + reply.event);
        console.info('Socket received', {event: reply.event, id: reply.id});
        if (pending.get(reply.id) !== reply.event) return;
        pending.delete(reply.id);
        if (pending.size === 0) finish();
      });

      socket.addEventListener('error', () => finish(Error('Connection failed')));
      socket.addEventListener('close', () => {
        if (pending.size !== 0) finish(Error('Socket closed before all replies arrived'));
      });
    });
  }

  async function run(names) {
    output.replaceChildren();
    if (!names.every((name) => eventPattern.test(name))) {
      show('Use 1 to 64 letters, numbers, dots, underscores, or hyphens. Start with a letter or number.');
      return;
    }
    sendButton.disabled = randomButton.disabled = true;
    try {
      await exchange(names);
      show('All ' + names.length + ' replies received');
    } catch (error) {
      show(error.message);
      console.error('Socket demo failed', error.message);
    } finally {
      sendButton.disabled = randomButton.disabled = false;
    }
  }

  sendButton.addEventListener('click', () => run([eventField.value.trim() || randomEvent()]));
  randomButton.addEventListener('click', () => run(Array.from({length: 3}, (_, index) => randomEvent() + '.' + (index + 1))));
})();
