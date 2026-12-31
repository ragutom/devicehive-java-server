import { once } from 'node:events';
import { createConnection, createServer, isIPv4 } from 'node:net';

const maxHeaderBytes = 8192;
const headerTimeout = 5000;
const headerEnd = Buffer.from('\r\n\r\n');
const fieldName = /^[!#$%&'*+.^_`|~0-9A-Za-z-]+$/;
const fieldValue = /^[\t\x20-\x7e]*$/;
const forwardedHeaders = [
    'sec-websocket-key', 'sec-websocket-version', 'sec-websocket-protocol',
    'sec-websocket-extensions', 'origin', 'authorization', 'cookie',
    'auth-deviceid', 'auth-devicekey'
];
const forbiddenHeaders = new Set(['host', 'forwarded', 'content-length', 'transfer-encoding']);

function readHead(socket) {
    return new Promise((resolve, reject) => {
        let buffered = Buffer.alloc(0);
        const timer = setTimeout(() => finish(new Error('Handshake timed out')), headerTimeout);

        function finish(error, result) {
            clearTimeout(timer);
            socket.pause();
            socket.off('data', onData);
            socket.off('error', finish);
            socket.off('close', onClose);
            if (error) reject(error);
            else resolve(result);
        }

        function onClose() {
            finish(new Error('Connection closed before the handshake'));
        }

        function onData(chunk) {
            buffered = Buffer.concat([buffered, chunk]);
            const end = buffered.indexOf(headerEnd);
            if (end === -1 && buffered.length <= maxHeaderBytes) return;
            if (end === -1 || end + headerEnd.length > maxHeaderBytes) {
                finish(new Error('Handshake exceeds the header limit'));
                return;
            }
            finish(null, {
                head: buffered.subarray(0, end).toString('latin1'),
                remaining: buffered.subarray(end + headerEnd.length)
            });
        }

        socket.on('data', onData);
        socket.once('error', finish);
        socket.once('close', onClose);
        socket.resume();
    });
}

function normalizeRequest({ head, remaining }, path, authority) {
    const [requestLine, ...lines] = head.split('\r\n');
    if (requestLine !== `GET ${path} HTTP/1.1` || remaining.length !== 0) return null;

    const headers = new Map();
    for (const line of lines) {
        const separator = line.indexOf(':');
        const name = line.slice(0, separator).toLowerCase();
        const rawValue = line.slice(separator + 1);
        if (separator < 1 || !fieldName.test(name) || !fieldValue.test(rawValue) ||
            headers.has(name) || forbiddenHeaders.has(name) || name.startsWith('x-forwarded-')) return null;
        headers.set(name, rawValue.trim());
    }
    if (headers.get('upgrade')?.toLowerCase() !== 'websocket' ||
        !headers.get('connection')?.toLowerCase().split(',').some(token => token.trim() === 'upgrade') ||
        headers.get('sec-websocket-version') !== '13' || !headers.get('sec-websocket-key')) return null;

    const request = [requestLine, `Host: ${authority}`, 'Upgrade: websocket', 'Connection: Upgrade'];
    for (const name of forwardedHeaders) {
        if (headers.has(name)) request.push(`${name}: ${headers.get(name)}`);
    }
    return request.join('\r\n') + '\r\n\r\n';
}

function reject(client, status) {
    if (client.destroyed) return;
    client.end(`HTTP/1.1 ${status}\r\nConnection: close\r\nContent-Length: 0\r\n\r\n`);
    client.destroySoon();
}

export function createDeviceListener({ path, authority, upstreamPort = 8082 }) {
    if (!/^(\/[A-Za-z0-9_-]+)+\/websocket$/.test(path) ||
        !/^[A-Za-z0-9.-]+:[1-9][0-9]{0,4}$/.test(authority) ||
        Number(authority.split(':')[1]) > 65535) throw new Error('Invalid device listener settings');

    return createServer(async client => {
        let upstream;
        let relaying = false;
        client.on('error', () => upstream?.destroy());
        client.on('close', () => upstream?.destroy());

        try {
            const request = normalizeRequest(await readHead(client), path, authority);
            if (!request) {
                reject(client, '400 Bad Request');
                return;
            }
            upstream = createConnection({ host: '127.0.0.1', port: upstreamPort });
            upstream.on('error', () => {
                if (relaying) client.destroy();
            });
            await once(upstream, 'connect');
            upstream.write(request);
            const response = await readHead(upstream);
            relaying = true;
            client.write(response.head + '\r\n\r\n', 'latin1');
            client.write(response.remaining);
            if (/^HTTP\/1\.1 101(?: |\r\n|$)/.test(response.head)) {
                client.pipe(upstream);
            } else {
                // Relay the error response while keeping further client bytes away from NGINX.
                upstream.setTimeout(headerTimeout, () => upstream.destroy());
                upstream.on('close', () => client.end());
            }
            upstream.pipe(client);
        } catch {
            reject(client, upstream ? '502 Bad Gateway' : '400 Bad Request');
            upstream?.destroy();
        }
    });
}

if (process.env.DEVICE_WS_BIND !== undefined) {
    const { DEVICE_WS_BIND: bind, DEVICE_WS_PATH: path, DEVICE_WS_AUTHORITY: authority,
        DEVICE_WS_PORT: port = '8080' } = process.env;
    if (!isIPv4(bind) || bind === '0.0.0.0') throw new Error('Select one device listener IPv4 address');
    if (!/^[1-9][0-9]{0,4}$/.test(port) || Number(port) > 65535 || !authority.endsWith(`:${port}`)) {
        throw new Error('Invalid device listener port');
    }
    const server = createDeviceListener({ path, authority });
    server.listen(Number(port), bind);
}
