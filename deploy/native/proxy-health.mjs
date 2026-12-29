// The internal proxy protocol is separate from the device-facing WebSocket API.
// A topic-list request exercises the proxy's Kafka connection without writing data.
const request = { id: 'dh03-health', t: 'topic', a: 'list' };
const socket = new WebSocket('ws://127.0.0.1:3000');

try {
    await new Promise((resolve, reject) => {
        socket.addEventListener('open', () => socket.send(JSON.stringify(request)), { once: true });
        socket.addEventListener('error', () => reject(new Error('WebSocket connection failed')), { once: true });
        socket.addEventListener('close', () => reject(new Error('WebSocket closed before the health response')), {
            once: true,
        });
        socket.addEventListener('message', ({ data }) => {
            try {
                const response = JSON.parse(data);
                if (response.id !== request.id) {
                    return;
                }
                if (response.t !== request.t || response.a !== request.a ||
                    response.s !== 0 || !Array.isArray(response.p?.t)) {
                    reject(new Error('Proxy could not list Kafka topics'));
                    return;
                }
                resolve();
            } catch {
                reject(new Error('Invalid proxy health response'));
            }
        });
    });
    console.log('Internal WebSocket proxy and Kafka communicator ready');
} catch (error) {
    console.error(error.message);
    process.exitCode = 1;
} finally {
    socket.close();
}
