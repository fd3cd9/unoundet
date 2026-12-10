const PORT = 3000;
const WebSocket = require('ws');

const wss = new WebSocket.Server({ port: PORT });
const rooms = new Map(); // roomCode -> Set of WebSocket clients

console.log(`UNO WebSocket Relay Server running on port ${PORT}`);

wss.on('connection', (ws) => {
    ws.roomCode = null;
    ws.playerId = Math.floor(Math.random() * 900000) + 100000;

    ws.on('message', (message) => {
        let data;
        try {
            data = JSON.parse(message);
        } catch (e) {
            return;
        }

        const type = data.type;

        if (type === 'create_room') {
            const roomCode = generateRoomCode();
            ws.roomCode = roomCode;
            rooms.set(roomCode, new Set([ws]));
            ws.send(JSON.stringify({ type: 'room_created', roomCode: roomCode, playerId: ws.playerId }));
            console.log(`Room created: ${roomCode} by ${ws.playerId}`);
        } 
        else if (type === 'join_room') {
            const roomCode = (data.roomCode || '').toUpperCase().trim();
            if (!rooms.has(roomCode)) {
                ws.send(JSON.stringify({ type: 'error', message: 'Room not found' }));
                return;
            }
            ws.roomCode = roomCode;
            rooms.get(roomCode).add(ws);
            ws.send(JSON.stringify({ type: 'room_joined', roomCode: roomCode, playerId: ws.playerId }));
            console.log(`Player ${ws.playerId} joined room ${roomCode}`);

            // Broadcast room update
            broadcastToRoom(roomCode, { type: 'player_joined', playerId: ws.playerId });
        }
        else if (type === 'relay' || type === 'action' || type === 'sync_state' || type === 'chat') {
            if (!ws.roomCode || !rooms.has(ws.roomCode)) return;
            // Broadcast message to all other peers in the room
            const roomClients = rooms.get(ws.roomCode);
            for (const client of roomClients) {
                if (client !== ws && client.readyState === WebSocket.OPEN) {
                    client.send(message);
                }
            }
        }
    });

    ws.on('close', () => {
        if (ws.roomCode && rooms.has(ws.roomCode)) {
            const roomClients = rooms.get(ws.roomCode);
            roomClients.delete(ws);
            console.log(`Player ${ws.playerId} left room ${ws.roomCode}`);
            if (roomClients.size === 0) {
                rooms.delete(ws.roomCode);
                console.log(`Room ${ws.roomCode} destroyed (empty)`);
            } else {
                broadcastToRoom(ws.roomCode, { type: 'player_left', playerId: ws.playerId });
            }
        }
    });
});

function generateRoomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    let code = '';
    for (let i = 0; i < 4; i++) {
        code += chars.charAt(Math.floor(Math.random() * chars.length));
    }
    return rooms.has(code) ? generateRoomCode() : code;
}

function broadcastToRoom(roomCode, data) {
    if (!rooms.has(roomCode)) return;
    const roomClients = rooms.get(roomCode);
    const msg = JSON.stringify(data);
    for (const client of roomClients) {
        if (client.readyState === WebSocket.OPEN) {
            client.send(msg);
        }
    }
}
