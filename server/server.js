const http = require('http');
const PORT = Number(process.env.PORT) || 3000;
const HOST = '0.0.0.0';
const WebSocket = require('ws');

const MAX_PLAYERS = 4;
const rooms = new Map(); // roomCode -> { code, hostId, started, peers: Map<playerId, { ws, id, name }> }

const server = http.createServer((req, res) => {
    if (req.url === '/health') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ status: 'ok', rooms: rooms.size }));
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

const wss = new WebSocket.Server({ server });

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
        });
    }
    return list;
}

function leaveCurrentRoom(ws) {
    if (!ws.roomCode || !rooms.has(ws.roomCode)) return;
    const room = rooms.get(ws.roomCode);
    room.peers.delete(ws.playerId);
    console.log(`Player ${ws.playerId} left room ${ws.roomCode}`);

    if (room.peers.size === 0) {
        rooms.delete(ws.roomCode);
        console.log(`Room ${ws.roomCode} destroyed (empty)`);
    } else {
        if (room.hostId === ws.playerId) {
            const firstRemaining = room.peers.values().next().value;
            if (firstRemaining) {
                room.hostId = firstRemaining.id;
            }
        }
        broadcastToRoom(room, {
            type: 'player_left',
            playerId: ws.playerId,
            hostId: room.hostId,
            peers: serializePeers(room),
        });
    }
    ws.roomCode = null;
}

wss.on('connection', (ws) => {
    ws.roomCode = null;
    ws.playerId = Math.floor(Math.random() * 900000) + 100000;
    ws.playerName = `Player ${ws.playerId % 1000}`;
    ws.isAlive = true;

    ws.on('pong', () => {
        ws.isAlive = true;
    });

    ws.on('message', (message) => {
        ws.isAlive = true;
        let data;
        try {
            data = JSON.parse(message.toString());
        } catch {
            return;
        }

        const type = data.type;

        if (type === 'ping') {
            if (ws.readyState === WebSocket.OPEN) {
                ws.send(JSON.stringify({ type: 'pong', ts: Date.now() }));
            }
            return;
        }

        if (type === 'create_room') {
            leaveCurrentRoom(ws);
            const roomCode = generateRoomCode();
            const playerName = String(data.name || ws.playerName).trim().slice(0, 24) || ws.playerName;
            ws.playerName = playerName;
            ws.roomCode = roomCode;

            const room = {
                code: roomCode,
                hostId: ws.playerId,
                started: false,
                peers: new Map([[ws.playerId, { ws, id: ws.playerId, name: playerName }]]),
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
            const room = rooms.get(roomCode);
            if (!room) {
                ws.send(JSON.stringify({ type: 'error', message: 'Room not found' }));
                return;
            }
            if (room.started) {
                ws.send(JSON.stringify({ type: 'error', message: 'Match already in progress' }));
                return;
            }
            if (room.peers.size >= MAX_PLAYERS) {
                ws.send(JSON.stringify({ type: 'error', message: 'Room is full (max 4 players)' }));
                return;
            }

            leaveCurrentRoom(ws);
            const playerName = String(data.name || ws.playerName).trim().slice(0, 24) || ws.playerName;
            ws.playerName = playerName;
            ws.roomCode = roomCode;
            room.peers.set(ws.playerId, { ws, id: ws.playerId, name: playerName });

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
        } else if (type === 'leave_room') {
            leaveCurrentRoom(ws);
        } else if (type === 'relay' || type === 'action' || type === 'sync_state' || type === 'chat') {
            if (!ws.roomCode || !rooms.has(ws.roomCode)) return;
            const room = rooms.get(ws.roomCode);

            if (type === 'relay' && ws.playerId === room.hostId) {
                if (data.action === 'start_game') {
                    room.started = true;
                } else if (data.action === 'return_to_lobby') {
                    room.started = false;
                }
            }

            const outbound = JSON.stringify({
                ...data,
                sender_id: ws.playerId,
            });

            for (const peer of room.peers.values()) {
                if (peer.ws !== ws && peer.ws.readyState === WebSocket.OPEN) {
                    peer.ws.send(outbound);
                }
            }
        }
    });

    ws.on('close', () => {
        leaveCurrentRoom(ws);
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

wss.on('close', () => {
    clearInterval(heartbeatInterval);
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
        if (peer.ws !== excludeWs && peer.ws.readyState === WebSocket.OPEN) {
            peer.ws.send(msg);
        }
    }
}
