const http = require('http');
const PORT = Number(process.env.PORT) || 3000;
const HOST = '0.0.0.0';
const WebSocket = require('ws');

const MAX_PLAYERS = 4;
const MAX_ROOMS = 50;
const MAX_CONNECTIONS = 200;
const MAX_PAYLOAD_BYTES = 64 * 1024; // 64 KB cap per WebSocket frame
const RATE_WINDOW_MS = 2000;
const RATE_MAX_MESSAGES = 40;
const RECONNECT_GRACE_MS = 3 * 60 * 1000;
const ROOM_IDLE_TTL_MS = 45 * 60 * 1000;
const HOST_ONLY_ACTIONS = new Set(['start_game', 'return_to_lobby', 'sync_state', 'room_settings']);

const rooms = new Map(); // roomCode -> { code, hostId, started, lastActivityAt, lastState, lastMaskedStates, peers }

const server = http.createServer((req, res) => {
    if (req.url === '/health') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ status: 'ok', rooms: rooms.size, connections: wss.clients.size }));
        return;
    }
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(`<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>Uno_Undete Relay Server</title></head>
<body style="font-family:system-ui,sans-serif;background:#0f172a;color:#e2e8f0;padding:2rem;line-height:1.6;">
  <h1 style="margin:0 0 0.5rem;">Uno_Undete WebSocket Relay Server</h1>
  <p style="margin:0;color:#94a3b8;">Relay is running on port ${PORT}. Active rooms: ${rooms.size}</p>
</body>
</html>`);
});

const wss = new WebSocket.Server({ server, maxPayload: MAX_PAYLOAD_BYTES });

server.listen(PORT, HOST, () => {
    console.log(`UNO WebSocket Relay Server listening on ${HOST}:${PORT} | Game WebSocket URL: ws://localhost:${PORT}`);
});

function serializePeers(room) {
    const list = [];
    for (const peer of room.peers.values()) {
        list.push({
            id: peer.id,
            name: peer.name,
            is_host: peer.id === room.hostId,
            disconnected: Boolean(peer.disconnected),
        });
    }
    return list;
}

function findPeerBySessionToken(room, sessionToken) {
    if (!sessionToken) return null;
    for (const peer of room.peers.values()) {
        if (peer.sessionToken && peer.sessionToken === sessionToken) {
            return peer;
        }
    }
    return null;
}

function pickNextHostId(room) {
    for (const p of room.peers.values()) {
        if (!p.disconnected && p.ws && p.ws.readyState === WebSocket.OPEN) {
            return p.id;
        }
    }
    const first = room.peers.values().next().value;
    return first ? first.id : 0;
}

function finalizePeerLeave(room, playerId, reason = 'left') {
    if (!room || !room.peers.has(playerId)) return;
    const peer = room.peers.get(playerId);
    if (peer.disconnectTimer) {
        clearTimeout(peer.disconnectTimer);
        peer.disconnectTimer = null;
    }
    room.peers.delete(playerId);
    if (room.lastMaskedStates) {
        delete room.lastMaskedStates[playerId];
    }
    console.log(`Player ${playerId} removed from room ${room.code} (${reason})`);

    if (room.peers.size === 0) {
        rooms.delete(room.code);
        console.log(`Room ${room.code} destroyed (empty)`);
        return;
    }

    let hostMigrated = false;
    if (room.hostId === playerId) {
        const nextId = pickNextHostId(room);
        if (nextId && nextId !== room.hostId) {
            room.hostId = nextId;
            hostMigrated = true;
        }
    }

    const peersList = serializePeers(room);
    for (const p of room.peers.values()) {
        if (p.ws && p.ws.readyState === WebSocket.OPEN) {
            const payload = {
                type: 'player_left',
                playerId,
                hostId: room.hostId,
                peers: peersList,
                reason,
            };
            if (hostMigrated && p.id === room.hostId && room.lastState) {
                payload.migratedState = room.lastState;
            }
            p.ws.send(JSON.stringify(payload));
        }
    }
}

function leaveCurrentRoom(ws) {
    if (!ws.roomCode || !rooms.has(ws.roomCode)) {
        ws.roomCode = null;
        return;
    }
    const room = rooms.get(ws.roomCode);
    const pid = ws.playerId;
    ws.roomCode = null;
    finalizePeerLeave(room, pid, 'left');
}

function handleSocketDisconnect(ws) {
    if (!ws.roomCode || !rooms.has(ws.roomCode)) return;
    const room = rooms.get(ws.roomCode);
    const peer = room.peers.get(ws.playerId);
    if (!peer || peer.ws !== ws) return;

    ws.roomCode = null;
    if (!room.started) {
        finalizePeerLeave(room, peer.id, 'left');
        return;
    }

    peer.ws = null;
    peer.disconnected = true;
    peer.disconnectedAt = Date.now();
    if (peer.disconnectTimer) {
        clearTimeout(peer.disconnectTimer);
    }
    peer.disconnectTimer = setTimeout(() => {
        if (rooms.has(room.code)) {
            finalizePeerLeave(room, peer.id, 'timeout');
        }
    }, RECONNECT_GRACE_MS);

    let hostMigrated = false;
    if (room.hostId === peer.id) {
        const nextId = pickNextHostId(room);
        if (nextId && nextId !== room.hostId) {
            room.hostId = nextId;
            hostMigrated = true;
        }
    }

    console.log(`Player ${peer.id} (${peer.name}) temporarily disconnected from active room ${room.code} (hostId=${room.hostId})`);
    const peersList = serializePeers(room);
    for (const p of room.peers.values()) {
        if (p.ws && p.ws.readyState === WebSocket.OPEN) {
            const msg = {
                type: 'peer_disconnected',
                playerId: peer.id,
                name: peer.name,
                hostId: room.hostId,
                peers: peersList,
            };
            if (hostMigrated && p.id === room.hostId && room.lastState) {
                msg.migratedState = room.lastState;
            }
            p.ws.send(JSON.stringify(msg));
        }
    }
}

function rebindPeerToRoom(room, peer, ws, rawName) {
    if (peer.disconnectTimer) {
        clearTimeout(peer.disconnectTimer);
        peer.disconnectTimer = null;
    }
    if (peer.ws && peer.ws !== ws) {
        const oldWs = peer.ws;
        oldWs.roomCode = null;
        try {
            oldWs.close(4000, 'Reconnected from another socket');
        } catch {}
    }

    const cleanName = String(rawName || peer.name).trim().slice(0, 24) || peer.name;
    peer.ws = ws;
    peer.name = cleanName;
    peer.disconnected = false;
    peer.disconnectedAt = 0;

    ws.roomCode = room.code;
    ws.playerId = peer.id;
    ws.playerName = cleanName;
    room.lastActivityAt = Date.now();

    const isHostNow = (peer.id === room.hostId);
    const snapshotForPeer = isHostNow
        ? (room.lastState || null)
        : ((room.lastMaskedStates && room.lastMaskedStates[peer.id]) || null);

    ws.send(JSON.stringify({
        type: 'room_rejoined',
        roomCode: room.code,
        playerId: peer.id,
        hostId: room.hostId,
        started: Boolean(room.started),
        peers: serializePeers(room),
        lastState: snapshotForPeer,
    }));

    console.log(`Player ${peer.id} (${cleanName}) rejoined room ${room.code}`);
    broadcastToRoom(room, {
        type: 'peer_reconnected',
        playerId: peer.id,
        name: cleanName,
        hostId: room.hostId,
        peers: serializePeers(room),
    }, ws);
}

function checkRateLimit(ws) {
    const now = Date.now();
    if (!ws._rateStart || now - ws._rateStart >= RATE_WINDOW_MS) {
        ws._rateStart = now;
        ws._rateCount = 1;
        return true;
    }
    ws._rateCount += 1;
    return ws._rateCount <= RATE_MAX_MESSAGES;
}

wss.on('connection', (ws) => {
    if (wss.clients.size > MAX_CONNECTIONS) {
        ws.close(1013, 'Server busy');
        return;
    }

    ws.roomCode = null;
    ws.playerId = Math.floor(Math.random() * 900000) + 100000;
    ws.playerName = `Player ${ws.playerId % 1000}`;
    ws.isAlive = true;
    ws._rateStart = Date.now();
    ws._rateCount = 0;

    ws.on('pong', () => {
        ws.isAlive = true;
    });

    ws.on('message', (message) => {
        ws.isAlive = true;
        if (!checkRateLimit(ws)) {
            ws.send(JSON.stringify({ type: 'error', code: 'RATE_LIMITED', message: 'Too many messages. Slow down.' }));
            ws.close(1008, 'Rate limit exceeded');
            return;
        }

        let data;
        try {
            data = JSON.parse(message.toString());
        } catch {
            return;
        }
        if (!data || typeof data !== 'object' || Array.isArray(data)) return;

        const type = String(data.type || '');

        if (type === 'ping') {
            if (ws.readyState === WebSocket.OPEN) {
                ws.send(JSON.stringify({ type: 'pong', ts: Date.now() }));
            }
            return;
        }

        if (type === 'create_room') {
            leaveCurrentRoom(ws);
            if (rooms.size >= MAX_ROOMS) {
                ws.send(JSON.stringify({ type: 'error', code: 'SERVER_FULL', message: 'Server room limit reached (max 50 rooms). Try again later.' }));
                return;
            }
            const roomCode = generateRoomCode();
            const playerName = String(data.name || ws.playerName).trim().slice(0, 24) || ws.playerName;
            const sessionToken = String(data.sessionToken || '').trim().slice(0, 64) || String(ws.playerId);
            ws.playerName = playerName;
            ws.roomCode = roomCode;

            const room = {
                code: roomCode,
                hostId: ws.playerId,
                started: false,
                lastActivityAt: Date.now(),
                lastState: null,
                lastMaskedStates: {},
                peers: new Map([[ws.playerId, {
                    ws,
                    id: ws.playerId,
                    name: playerName,
                    sessionToken,
                    disconnected: false,
                    disconnectedAt: 0,
                    disconnectTimer: null,
                }]]),
            };
            rooms.set(roomCode, room);

            ws.send(JSON.stringify({
                type: 'room_created',
                roomCode,
                playerId: ws.playerId,
                hostId: room.hostId,
                peers: serializePeers(room),
            }));
            console.log(`Room created: ${roomCode} by ${ws.playerId} (${playerName})`);
        } else if (type === 'join_room') {
            const roomCode = String(data.roomCode || '').toUpperCase().trim();
            const sessionToken = String(data.sessionToken || '').trim().slice(0, 64);
            const room = rooms.get(roomCode);
            if (!room) {
                ws.send(JSON.stringify({ type: 'error', code: 'ROOM_NOT_FOUND', message: 'Room not found' }));
                return;
            }

            const existingPeer = findPeerBySessionToken(room, sessionToken);
            if (existingPeer) {
                if (ws.roomCode && ws.roomCode !== roomCode) {
                    leaveCurrentRoom(ws);
                }
                rebindPeerToRoom(room, existingPeer, ws, data.name);
                return;
            }

            if (room.started) {
                ws.send(JSON.stringify({ type: 'error', code: 'MATCH_IN_PROGRESS', message: 'Match already in progress' }));
                return;
            }
            if (room.peers.size >= MAX_PLAYERS) {
                ws.send(JSON.stringify({ type: 'error', code: 'ROOM_FULL', message: 'Room is full (max 4 players)' }));
                return;
            }

            leaveCurrentRoom(ws);
            const playerName = String(data.name || ws.playerName).trim().slice(0, 24) || ws.playerName;
            ws.playerName = playerName;
            ws.roomCode = roomCode;
            room.lastActivityAt = Date.now();
            room.peers.set(ws.playerId, {
                ws,
                id: ws.playerId,
                name: playerName,
                sessionToken: sessionToken || String(ws.playerId),
                disconnected: false,
                disconnectedAt: 0,
                disconnectTimer: null,
            });

            const peers = serializePeers(room);
            ws.send(JSON.stringify({
                type: 'room_joined',
                roomCode,
                playerId: ws.playerId,
                hostId: room.hostId,
                peers,
            }));
            console.log(`Player ${ws.playerId} (${playerName}) joined room ${roomCode}`);

            broadcastToRoom(room, {
                type: 'player_joined',
                playerId: ws.playerId,
                name: playerName,
                hostId: room.hostId,
                peers,
            }, ws);
        } else if (type === 'rejoin_room') {
            const roomCode = String(data.roomCode || '').toUpperCase().trim();
            const sessionToken = String(data.sessionToken || '').trim().slice(0, 64);
            const room = rooms.get(roomCode);
            if (!room) {
                ws.send(JSON.stringify({ type: 'error', code: 'ROOM_NOT_FOUND', message: 'Room no longer exists' }));
                return;
            }
            const peer = findPeerBySessionToken(room, sessionToken);
            if (!peer) {
                ws.send(JSON.stringify({ type: 'error', code: 'REJOIN_FAILED', message: 'Player slot not found in room' }));
                return;
            }
            if (ws.roomCode && ws.roomCode !== roomCode) {
                leaveCurrentRoom(ws);
            }
            rebindPeerToRoom(room, peer, ws, data.name);
        } else if (type === 'leave_room') {
            leaveCurrentRoom(ws);
        } else if (type === 'host_snapshot') {
            if (!ws.roomCode || !rooms.has(ws.roomCode)) return;
            const room = rooms.get(ws.roomCode);
            if (ws.playerId !== room.hostId) return; // Strict host-only snapshot
            room.lastActivityAt = Date.now();
            if (data.payload && typeof data.payload === 'object') {
                if (data.payload.is_game_over) {
                    room.lastState = null;
                    room.lastMaskedStates = {};
                    room.started = false;
                } else {
                    room.lastState = data.payload;
                }
            }
        } else if (type === 'relay' || type === 'action' || type === 'sync_state' || type === 'chat') {
            if (!ws.roomCode || !rooms.has(ws.roomCode)) return;
            const room = rooms.get(ws.roomCode);
            const action = String(data.action || '');
            room.lastActivityAt = Date.now();

            // Prevent non-host spoofing of host-authoritative actions
            if (HOST_ONLY_ACTIONS.has(action) && ws.playerId !== room.hostId) {
                return;
            }

            if (type === 'relay' && ws.playerId === room.hostId) {
                if (action === 'start_game') {
                    room.started = true;
                    room.lastState = null;
                    room.lastMaskedStates = {};
                } else if (action === 'return_to_lobby') {
                    room.started = false;
                    room.lastState = null;
                    room.lastMaskedStates = {};
                } else if (action === 'sync_state' && data.payload && typeof data.payload === 'object') {
                    const tid = Number(data.target_id || 0);
                    if (tid > 0) {
                        if (data.payload.is_game_over) {
                            delete room.lastMaskedStates[tid];
                        } else {
                            room.lastMaskedStates[tid] = data.payload;
                        }
                    } else if (data.payload.is_game_over) {
                        room.lastState = null;
                        room.lastMaskedStates = {};
                        room.started = false;
                    } else {
                        room.lastState = data.payload;
                    }
                }
            }

            const targetId = Number(data.target_id || 0);
            const outboundObj = {
                ...data,
                sender_id: ws.playerId, // Always overwrite any client-provided sender_id
            };
            delete outboundObj.target_id;
            const outbound = JSON.stringify(outboundObj);

            if (targetId > 0) {
                const targetPeer = room.peers.get(targetId);
                if (targetPeer && targetPeer.ws && targetPeer.ws !== ws && targetPeer.ws.readyState === WebSocket.OPEN) {
                    targetPeer.ws.send(outbound);
                }
            } else {
                for (const peer of room.peers.values()) {
                    if (peer.ws && peer.ws !== ws && peer.ws.readyState === WebSocket.OPEN) {
                        peer.ws.send(outbound);
                    }
                }
            }
        }
    });

    ws.on('close', () => {
        handleSocketDisconnect(ws);
    });
});

const heartbeatInterval = setInterval(() => {
    for (const ws of wss.clients) {
        if (ws.isAlive === false) {
            ws.terminate();
            continue;
        }
        ws.isAlive = false;
        try {
            ws.ping();
        } catch {
            ws.terminate();
        }
    }
}, 20000);

const roomCleanupInterval = setInterval(() => {
    const now = Date.now();
    for (const [code, room] of rooms.entries()) {
        if (now - room.lastActivityAt > ROOM_IDLE_TTL_MS) {
            console.log(`Room ${code} expired due to inactivity.`);
            for (const peer of room.peers.values()) {
                if (peer.disconnectTimer) {
                    clearTimeout(peer.disconnectTimer);
                }
                if (peer.ws && peer.ws.readyState === WebSocket.OPEN) {
                    peer.ws.roomCode = null;
                    peer.ws.send(JSON.stringify({ type: 'error', code: 'ROOM_NOT_FOUND', message: 'Room closed due to inactivity' }));
                }
            }
            rooms.delete(code);
        }
    }
}, 60000);

wss.on('close', () => {
    clearInterval(heartbeatInterval);
    clearInterval(roomCleanupInterval);
});

function generateRoomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    let code = '';
    for (let i = 0; i < 4; i++) {
        code += chars.charAt(Math.floor(Math.random() * chars.length));
    }
    return rooms.has(code) ? generateRoomCode() : code;
}

function broadcastToRoom(room, data, excludeWs = null) {
    const msg = JSON.stringify(data);
    for (const peer of room.peers.values()) {
        if (peer.ws && peer.ws !== excludeWs && peer.ws.readyState === WebSocket.OPEN) {
            peer.ws.send(msg);
        }
    }
}
