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

const MAX_NICK_LEN = 24;

function incrementNameAttempt(name) {
    const clean = String(name || 'Player').trim().slice(0, MAX_NICK_LEN) || 'Player';
    const match = clean.match(/^(.*?)(\d+)(\D*)$/);
    if (match) {
        const prefix = match[1];
        const numStr = match[2];
        const tail = match[3];
        let nextNumStr;
        if (numStr.length <= 15) {
            nextNumStr = String(Number(numStr) + 1);
        } else {
            nextNumStr = String(BigInt(numStr) + 1n);
        }
        const maxRest = Math.max(0, MAX_NICK_LEN - nextNumStr.length);
        let newPrefix = prefix;
        let newTail = tail;
        if (newPrefix.length + newTail.length > maxRest) {
            if (newPrefix.length >= maxRest) {
                newPrefix = newPrefix.slice(0, maxRest);
                newTail = '';
            } else {
                newTail = newTail.slice(0, maxRest - newPrefix.length);
            }
        }
        return (newPrefix + nextNumStr + newTail).slice(0, MAX_NICK_LEN);
    }
    const base = clean.slice(0, MAX_NICK_LEN - 1);
    return `${base}2`;
}

function resolveUniquePeerName(room, rawName, fallbackName = 'Player', excludePeerId = 0) {
    const fallback = String(fallbackName || 'Player').trim().slice(0, MAX_NICK_LEN) || 'Player';
    let candidate = String(rawName || fallback).trim().slice(0, MAX_NICK_LEN) || fallback;
    const taken = new Set();
    for (const peer of room.peers.values()) {
        if (peer.id === excludePeerId) continue;
        const norm = String(peer.name || '').trim().toLowerCase();
        if (norm) taken.add(norm);
    }
    for (let i = 0; i < 200; i++) {
        if (!taken.has(candidate.toLowerCase())) {
            return candidate;
        }
        const next = incrementNameAttempt(candidate);
        if (next.toLowerCase() === candidate.toLowerCase()) {
            break;
        }
        candidate = next;
    }
    for (let suffix = 2; suffix < 1000; suffix++) {
        const s = String(suffix);
        const fb = `${candidate.slice(0, Math.max(1, MAX_NICK_LEN - s.length))}${s}`;
        if (!taken.has(fb.toLowerCase())) {
            return fb;
        }
    }
    return candidate;
}

function assignStatKey(room, sessionToken, browserToken, cleanName) {
    const nameNorm = String(cleanName || 'Player').trim().toLowerCase() || 'player';
    const baseKey = browserToken ? `bt:${browserToken}:${nameNorm}` : `st:${sessionToken}`;
    for (const peer of room.peers.values()) {
        if (peer.sessionToken !== sessionToken && peer.statKey === baseKey) {
            return `st:${sessionToken}`;
        }
    }
    return baseKey;
}

function serializePeers(room) {
    const list = [];
    for (const peer of room.peers.values()) {
        const st = (room.stats && room.stats.get(peer.statKey)) || { wins: 0, losses: 0 };
        list.push({
            id: peer.id,
            name: peer.name,
            is_host: peer.id === room.hostId,
            disconnected: Boolean(peer.disconnected),
            wins: Number(st.wins || 0),
            losses: Number(st.losses || 0),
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

function findDisconnectedRejoinPeer(room, browserToken, cleanName) {
    const disc = [];
    for (const peer of room.peers.values()) {
        if (peer.disconnected) {
            disc.push(peer);
        }
    }
    if (disc.length === 0) return null;

    const nameNorm = String(cleanName || '').trim().toLowerCase();
    if (browserToken) {
        const exactBoth = disc.find(
            (p) => p.browserToken && p.browserToken === browserToken && p.name.trim().toLowerCase() === nameNorm
        );
        if (exactBoth) return exactBoth;

        const byBrowser = disc.find((p) => p.browserToken && p.browserToken === browserToken);
        if (byBrowser) return byBrowser;
    }

    if (nameNorm && nameNorm !== 'player') {
        const byName = disc.filter((p) => p.name.trim().toLowerCase() === nameNorm);
        if (byName.length === 1) return byName[0];
    }

    if (room.started && disc.length === 1) {
        return disc[0];
    }

    return null;
}

function recordMatchResults(room, results) {
    if (!room || room.matchSeq <= 0 || room.matchStatsRecorded) return false;
    if (!Array.isArray(results) || results.length === 0) return false;

    const entries = [];
    const seen = new Set();
    for (const r of results) {
        const pid = Number(r && r.id || 0);
        if (!pid || seen.has(pid)) continue;
        seen.add(pid);
        entries.push({ pid, rank: Number(r && r.rank || 0) });
    }
    if (entries.length === 0) return false;

    const firstId = entries[0].pid;
    const lastId = entries[entries.length - 1].pid;
    const allSameRank = entries.length >= 2 && entries.every((e) => e.rank === entries[0].rank);
    if (allSameRank) {
        room.matchStatsRecorded = true;
        return false;
    }
    let maxRank = 0;
    for (const e of entries) {
        if (e.rank > maxRank) maxRank = e.rank;
    }

    let updated = false;
    for (const e of entries) {
        const peer = room.peers.get(e.pid);
        const statKey = (peer && peer.statKey) || (room.matchParticipants && room.matchParticipants.get(e.pid));
        if (!statKey) continue;

        const cur = room.stats.get(statKey) || { wins: 0, losses: 0 };
        const isWin = (e.rank === 1) || (maxRank === 0 && e.pid === firstId);
        const isLoss = (entries.length >= 2) && (
            (maxRank > 1 && e.rank === maxRank) ||
            (maxRank === 0 && e.pid === lastId && e.pid !== firstId)
        );
        if (isWin) {
            cur.wins += 1;
            updated = true;
        } else if (isLoss) {
            cur.losses += 1;
            updated = true;
        }
        room.stats.set(statKey, cur);
    }

    room.matchStatsRecorded = true;
    if (!updated) return false;

    broadcastToRoom(room, {
        type: 'stats_updated',
        hostId: room.hostId,
        matchSeq: room.matchSeq,
        peers: serializePeers(room),
    });
    return true;
}

function maybeRecordFromGameOverPayload(room, payload) {
    if (!room || room.matchStatsRecorded || !payload || !payload.is_game_over) return;
    const pList = Array.isArray(payload.players) ? payload.players : [];
    if (pList.length === 0) return;
    const ranked = pList
        .filter((p) => Number(p && p.finished_rank || 0) > 0)
        .sort((a, b) => Number(a.finished_rank) - Number(b.finished_rank));
    if (ranked.length < pList.length) return;
    const hasHuman = ranked.some((p) => !p.is_bot);
    if (!hasHuman) return;
    recordMatchResults(
        room,
        ranked.map((p) => ({ id: Number(p.id), rank: Number(p.finished_rank) }))
    );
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
    if (room.finishedPlayerIds) {
        room.finishedPlayerIds.delete(playerId);
    }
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

function rebindPeerToRoom(room, peer, ws, rawName, newSessionToken = '', newBrowserToken = '') {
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

    const cleanName = resolveUniquePeerName(room, rawName, peer.name, peer.id);
    peer.ws = ws;
    peer.name = cleanName;
    if (newSessionToken) {
        peer.sessionToken = newSessionToken;
    }
    if (newBrowserToken && !peer.browserToken) {
        peer.browserToken = newBrowserToken;
    }
    peer.disconnected = false;
    peer.disconnectedAt = 0;

    // If current host is offline or missing, promote rejoining player so match never stalls
    const currentHost = room.peers.get(room.hostId);
    if (!currentHost || currentHost.disconnected || !currentHost.ws || currentHost.ws.readyState !== WebSocket.OPEN) {
        room.hostId = peer.id;
    }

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
        assignedName: cleanName,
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
            const browserToken = String(data.browserToken || '').trim().slice(0, 64);
            ws.playerName = playerName;
            ws.roomCode = roomCode;

            const room = {
                code: roomCode,
                hostId: ws.playerId,
                started: false,
                lastActivityAt: Date.now(),
                lastState: null,
                lastMaskedStates: {},
                finishedPlayerIds: new Set(),
                stats: new Map(),
                matchSeq: 0,
                matchStatsRecorded: false,
                matchParticipants: new Map(),
                teams: new Map(),
                peers: new Map(),
            };
            const statKey = assignStatKey(room, sessionToken, browserToken, playerName);
            room.peers.set(ws.playerId, {
                ws,
                id: ws.playerId,
                name: playerName,
                sessionToken,
                browserToken,
                statKey,
                disconnected: false,
                disconnectedAt: 0,
                disconnectTimer: null,
            });
            rooms.set(roomCode, room);

            ws.send(JSON.stringify({
                type: 'room_created',
                roomCode,
                playerId: ws.playerId,
                hostId: room.hostId,
                assignedName: playerName,
                peers: serializePeers(room),
            }));
            console.log(`Room created: ${roomCode} by ${ws.playerId} (${playerName})`);
        } else if (type === 'join_room') {
            const roomCode = String(data.roomCode || '').toUpperCase().trim();
            const sessionToken = String(data.sessionToken || '').trim().slice(0, 64);
            const browserToken = String(data.browserToken || '').trim().slice(0, 64);
            const playerName = String(data.name || ws.playerName).trim().slice(0, 24) || ws.playerName;
            const room = rooms.get(roomCode);
            if (!room) {
                ws.send(JSON.stringify({ type: 'error', code: 'ROOM_NOT_FOUND', message: 'Room not found' }));
                return;
            }

            let existingPeer = findPeerBySessionToken(room, sessionToken);
            if (!existingPeer) {
                existingPeer = findDisconnectedRejoinPeer(room, browserToken, playerName);
            }
            if (existingPeer) {
                if (ws.roomCode && ws.roomCode !== roomCode) {
                    leaveCurrentRoom(ws);
                }
                rebindPeerToRoom(room, existingPeer, ws, playerName, sessionToken, browserToken);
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
            const uniqueName = resolveUniquePeerName(room, playerName, ws.playerName);
            ws.playerName = uniqueName;
            ws.roomCode = roomCode;
            room.lastActivityAt = Date.now();
            const finalSessionToken = sessionToken || String(ws.playerId);
            const statKey = assignStatKey(room, finalSessionToken, browserToken, uniqueName);
            room.peers.set(ws.playerId, {
                ws,
                id: ws.playerId,
                name: uniqueName,
                sessionToken: finalSessionToken,
                browserToken,
                statKey,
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
                assignedName: uniqueName,
                peers,
            }));
            console.log(`Player ${ws.playerId} (${uniqueName}) joined room ${roomCode}`);

            broadcastToRoom(room, {
                type: 'player_joined',
                playerId: ws.playerId,
                name: uniqueName,
                hostId: room.hostId,
                peers,
            }, ws);
        } else if (type === 'rejoin_room') {
            const roomCode = String(data.roomCode || '').toUpperCase().trim();
            const sessionToken = String(data.sessionToken || '').trim().slice(0, 64);
            const browserToken = String(data.browserToken || '').trim().slice(0, 64);
            const playerName = String(data.name || ws.playerName).trim().slice(0, 24) || ws.playerName;
            const room = rooms.get(roomCode);
            if (!room) {
                ws.send(JSON.stringify({ type: 'error', code: 'ROOM_NOT_FOUND', message: 'Room no longer exists' }));
                return;
            }
            let peer = findPeerBySessionToken(room, sessionToken);
            if (!peer) {
                peer = findDisconnectedRejoinPeer(room, browserToken, playerName);
            }
            if (!peer) {
                ws.send(JSON.stringify({ type: 'error', code: 'REJOIN_FAILED', message: 'Player slot not found in room' }));
                return;
            }
            if (ws.roomCode && ws.roomCode !== roomCode) {
                leaveCurrentRoom(ws);
            }
            rebindPeerToRoom(room, peer, ws, playerName, sessionToken, browserToken);
        } else if (type === 'leave_room') {
            leaveCurrentRoom(ws);
        } else if (type === 'record_match_result') {
            if (!ws.roomCode || !rooms.has(ws.roomCode)) return;
            const room = rooms.get(ws.roomCode);
            if (ws.playerId !== room.hostId) return; // Strict host-only match result recording
            room.lastActivityAt = Date.now();
            recordMatchResults(room, data.results);
        } else if (type === 'host_snapshot') {
            if (!ws.roomCode || !rooms.has(ws.roomCode)) return;
            const room = rooms.get(ws.roomCode);
            if (ws.playerId !== room.hostId) return; // Strict host-only snapshot
            room.lastActivityAt = Date.now();
            if (data.payload && typeof data.payload === 'object') {
                if (data.payload.is_game_over) {
                    maybeRecordFromGameOverPayload(room, data.payload);
                    room.lastState = null;
                    room.lastMaskedStates = {};
                    room.started = false;
                    if (room.finishedPlayerIds) room.finishedPlayerIds.clear();
                    if (room.teams) room.teams.clear();
                } else {
                    room.lastState = data.payload;
                    syncFinishedPlayersFromState(room, data.payload);
                    syncTeamsFromState(room, data.payload);
                }
            }
        } else if (type === 'chat') {
            if (!ws.roomCode || !rooms.has(ws.roomCode)) return;
            const room = rooms.get(ws.roomCode);
            const peer = room.peers.get(ws.playerId);
            if (!peer) return;
            room.lastActivityAt = Date.now();

            const rawText = String(data.text !== undefined ? data.text : (data.payload && data.payload.text) || '').trim();
            if (!rawText) return;

            const now = Date.now();
            if (ws._lastChatAt && now - ws._lastChatAt < 800) return;
            ws._lastChatAt = now;

            const cleanText = rawText.slice(0, 100);
            const isSpectatorMsg = Boolean(room.started && room.finishedPlayerIds && room.finishedPlayerIds.has(peer.id));
            const reqChannel = String(data.channel || (data.payload && data.payload.channel) || '').toLowerCase();
            const senderTeam = (room.teams && room.teams.get(peer.id)) || 0;
            const isTeamMsg = Boolean(!isSpectatorMsg && reqChannel === 'team' && room.started && (senderTeam === 1 || senderTeam === 2));
            const chatPayload = {
                type: 'chat',
                sender_id: peer.id,
                sender_name: peer.name,
                text: cleanText,
                spectator: isSpectatorMsg,
                team_msg: isTeamMsg,
                ts: now,
            };
            if (isSpectatorMsg) {
                broadcastToSpectators(room, chatPayload);
            } else if (isTeamMsg) {
                broadcastToTeam(room, senderTeam, chatPayload);
            } else {
                broadcastToRoom(room, chatPayload);
            }
        } else if (type === 'relay' || type === 'action' || type === 'sync_state') {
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
                    if (room.finishedPlayerIds) room.finishedPlayerIds.clear();
                    if (!room.teams) room.teams = new Map();
                    room.teams.clear();
                    if (data.payload && typeof data.payload === 'object') {
                        if (data.payload.team_map && typeof data.payload.team_map === 'object') {
                            syncTeamsFromMap(room, data.payload.team_map);
                        }
                        if (data.payload.initial_state && typeof data.payload.initial_state === 'object') {
                            syncTeamsFromState(room, data.payload.initial_state);
                        }
                    }
                    room.matchSeq = (room.matchSeq || 0) + 1;
                    room.matchStatsRecorded = false;
                    room.matchParticipants = new Map();
                    for (const p of room.peers.values()) {
                        room.matchParticipants.set(p.id, p.statKey);
                    }
                } else if (action === 'return_to_lobby') {
                    room.started = false;
                    room.lastState = null;
                    room.lastMaskedStates = {};
                    if (room.finishedPlayerIds) room.finishedPlayerIds.clear();
                    if (room.teams) room.teams.clear();
                } else if (action === 'sync_state' && data.payload && typeof data.payload === 'object') {
                    const tid = Number(data.target_id || 0);
                    if (tid > 0) {
                        if (data.payload.is_game_over) {
                            maybeRecordFromGameOverPayload(room, data.payload);
                            delete room.lastMaskedStates[tid];
                        } else {
                            room.lastMaskedStates[tid] = data.payload;
                        }
                    } else if (data.payload.is_game_over) {
                        maybeRecordFromGameOverPayload(room, data.payload);
                        room.lastState = null;
                        room.lastMaskedStates = {};
                        room.started = false;
                        if (room.finishedPlayerIds) room.finishedPlayerIds.clear();
                        if (room.teams) room.teams.clear();
                    } else {
                        room.lastState = data.payload;
                        syncFinishedPlayersFromState(room, data.payload);
                        syncTeamsFromState(room, data.payload);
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

function syncFinishedPlayersFromState(room, statePayload) {
    if (!room) return;
    if (!room.finishedPlayerIds) {
        room.finishedPlayerIds = new Set();
    }
    room.finishedPlayerIds.clear();
    if (!statePayload || statePayload.is_game_over) return;
    const pList = Array.isArray(statePayload.players) ? statePayload.players : [];
    for (const p of pList) {
        if (p && Number(p.finished_rank || 0) > 0) {
            room.finishedPlayerIds.add(Number(p.id));
        }
    }
}

function syncTeamsFromMap(room, teamMap) {
    if (!room || !teamMap || typeof teamMap !== 'object') return;
    if (!room.teams) room.teams = new Map();
    for (const [k, v] of Object.entries(teamMap)) {
        const pid = Number(k);
        const t = Number(v);
        if (pid > 0 && (t === 1 || t === 2)) {
            room.teams.set(pid, t);
        }
    }
}

function syncTeamsFromState(room, statePayload) {
    if (!room || !statePayload || typeof statePayload !== 'object') return;
    if (!room.teams) room.teams = new Map();
    if (!statePayload.team_2v2_active) return;
    const pList = Array.isArray(statePayload.players) ? statePayload.players : [];
    for (const p of pList) {
        const pid = Number(p && p.id || 0);
        const t = Number(p && p.team || 0);
        if (pid > 0 && (t === 1 || t === 2)) {
            room.teams.set(pid, t);
        }
    }
}

function broadcastToRoom(room, data, excludeWs = null) {
    const msg = JSON.stringify(data);
    for (const peer of room.peers.values()) {
        if (peer.ws && peer.ws !== excludeWs && peer.ws.readyState === WebSocket.OPEN) {
            peer.ws.send(msg);
        }
    }
}

function broadcastToTeam(room, teamId, data) {
    if (!room || !room.teams) return;
    const msg = JSON.stringify(data);
    for (const peer of room.peers.values()) {
        if (room.finishedPlayerIds && room.finishedPlayerIds.has(peer.id)) continue;
        if (room.teams.get(peer.id) === teamId && peer.ws && peer.ws.readyState === WebSocket.OPEN) {
            peer.ws.send(msg);
        }
    }
}

function broadcastToSpectators(room, data) {
    if (!room || !room.finishedPlayerIds) return;
    const msg = JSON.stringify(data);
    for (const peer of room.peers.values()) {
        if (room.finishedPlayerIds.has(peer.id) && peer.ws && peer.ws.readyState === WebSocket.OPEN) {
            peer.ws.send(msg);
        }
    }
}
