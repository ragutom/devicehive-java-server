import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createConnection, createServer } from 'node:net';
import test from 'node:test';
import { createDeviceListener } from '../legacy-device-ws.mjs';

const opening = [
    'GET /api/websocket HTTP/1.1',
    'Upgrade: websocket',
    'Connection: Upgrade',
    'Sec-WebSocket-Version: 13',
    'Sec-WebSocket-Key: MDEyMzQ1Njc4OWFiY2RlZg==',
    'Sec-WebSocket-Protocol: device-hive, devicehive',
    'Authorization: Synthetic fixture'
];
const upgrade = 'HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n';

async function listen(server, address = '127.0.0.1') {
    server.listen(0, address);
    await once(server, 'listening');
    return server.address().port;
}

async function openClient(t, port) {
    const client = createConnection({ port, host: '127.0.0.2' });
    t.after(() => client.destroy());
    await once(client, 'connect');
    return client;
}

test('device listener normalizes one handshake and relays the upgraded connection', { timeout: 10000 }, async t => {
    let normalized;
    const upstream = createServer(socket => {
        t.after(() => socket.destroy());
        socket.setEncoding('latin1');
        let request = '';
        function receive(chunk) {
            request += chunk;
            if (!request.endsWith('\r\n\r\n')) return;
            normalized = request;
            socket.off('data', receive);
            socket.write(upgrade);
            socket.on('data', frame => socket.write(frame, 'latin1'));
        }
        socket.on('data', receive);
    });
    t.after(() => upstream.close());
    const upstreamPort = await listen(upstream);
    const listener = createDeviceListener({ path: '/api/websocket', authority: 'devices.example:18080', upstreamPort });
    t.after(() => listener.close());
    const port = await listen(listener, '127.0.0.2');
    const client = await openClient(t, port);
    client.write(opening.slice(0, 3).join('\r\n') + '\r\n');
    client.write(opening.slice(3).join('\r\n') + '\r\n\r\n');
    const [response] = await once(client, 'data');
    assert.equal(response.toString(), upgrade);
    assert.match(normalized, /\r\nHost: devices\.example:18080\r\n/);
    assert.match(normalized, /\r\nauthorization: Synthetic fixture\r\n/);
    assert.match(normalized, /\r\nsec-websocket-protocol: device-hive, devicehive\r\n/);
    const frame = Buffer.from([0x82, 0x02, 0, 255]);
    client.write(frame);
    const [echo] = await once(client, 'data');
    assert.deepEqual(echo, frame);
});

test('listener rejects supplied Host, ambiguous headers, and non-device requests', { timeout: 10000 }, async t => {
    let upstreamConnections = 0;
    const upstream = createServer(socket => {
        upstreamConnections++;
        socket.destroy();
    });
    t.after(() => upstream.close());
    const upstreamPort = await listen(upstream);
    const listener = createDeviceListener({ path: '/api/websocket', authority: 'devices.example:8080', upstreamPort });
    t.after(() => listener.close());
    const port = await listen(listener, '127.0.0.2');
    const invalid = [
        [...opening, 'Host: devices.example:8080'],
        [...opening, 'hOsT:'],
        [...opening, 'Host : devices.example:8080'],
        [...opening, 'X-Forwarded-Host: example.test'],
        [...opening, 'Content-Length: 0'],
        [...opening, 'Sec-WebSocket-Key: other'],
        ['GET http://devices.example:8080/api/websocket HTTP/1.1', ...opening.slice(1)],
        ['GET /api/rest/info HTTP/1.1', ...opening.slice(1)]
    ];
    for (const headers of invalid) {
        const client = await openClient(t, port);
        client.write(headers.join('\r\n') + '\r\n\r\n');
        const [response] = await once(client, 'data');
        assert.match(response.toString(), /^HTTP\/1\.1 400 /);
    }
    assert.equal(upstreamConnections, 0);
});
