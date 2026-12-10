import express from 'express';
import http from 'http';
import path from 'path';
import { fileURLToPath } from 'url';
import { WebSocketServer, WebSocket } from 'ws';
import { GameEngine } from './src/shared/gameEngine.ts';
import { performBotTurnStep } from './src/shared/botAi.ts';
import { CardColor, defaultRoomSettings, RoomSettings } from './src/shared/types.ts';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const PORT = Number(process.env.PORT) || 3000;
const HOST = '0.0.0.0';

interface RoomMember {
  id: number;
  name: string;
  isBot: boolean;
  connected: boolean;
  sessionToken: string;
  ws: WebSocket | null;
}

interface ChatMessage {
  id: string;
  senderId: number;
  senderName: string;
  text: string;
  timestamp: number;
}

interface Room {
  code: string;
  hostId: number;
  settings: RoomSettings;
  members: RoomMember[];
  engine: GameEngine | null;
  started: boolean;
  botTimer: NodeJS.Timeout | null;
  chat: ChatMessage[];
}

interface ClientSocket extends WebSocket {
  roomCode?: string;
  playerId?: number;
  sessionToken?: string;
}

const rooms = new Map<string, Room>();
let nextPlayerId = 1001;

function generateRoomCode(): string {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let code = '';
  for (let i = 0; i < 4; i++) {
    code += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return rooms.has(code) ? generateRoomCode() : code;
}

function sendJson(ws: WebSocket | null, payload: unknown): void {
  if (ws && ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(payload));
  }
}

function broadcastRoomState(room: Room): void {
  const lobbyPayload = {
    type: 'room_state',
    roomCode: room.code,
    hostId: room.hostId,
    started: room.started,
    settings: room.settings,
    members: room.members.map((m) => ({
      id: m.id,
      name: m.name,
      isBot: m.isBot,
      connected: m.connected,
    })),
    chat: room.chat.slice(-40),
  };

  for (const m of room.members) {
    if (!m.isBot && m.ws) {
      sendJson(m.ws, lobbyPayload);
      if (room.started && room.engine) {
        sendJson(m.ws, {
          type: 'game_state',
          state: room.engine.toClientState(m.id),
          results: room.engine.isGameOver ? room.engine.getResults() : null,
        });
      }
    }
  }
}

function scheduleBotIfNeeded(room: Room): void {
  if (room.botTimer) {
    clearTimeout(room.botTimer);
    room.botTimer = null;
  }
  if (!room.started || !room.engine || room.engine.isGameOver) return;

  const engine = room.engine;
  let actingBotId: number | null = null;

  if (engine.pendingTrade) {
    const target = engine.findPlayer(engine.pendingTrade.toId);
    if (target?.isBot) {
      actingBotId = target.id;
    }
  } else {
    const current = engine.getCurrentPlayer();
    if (current?.isBot) {
      actingBotId = current.id;
    }
  }

  if (actingBotId !== null) {
    const botId = actingBotId;
    room.botTimer = setTimeout(() => {
      room.botTimer = null;
      if (!room.engine || room.engine.isGameOver) return;
      performBotTurnStep(room.engine, botId);
      broadcastRoomState(room);
      scheduleBotIfNeeded(room);
    }, 900);
  }
}

function removeHumanFromRoom(ws: ClientSocket): void {
  if (!ws.roomCode || !ws.playerId) return;
  const room = rooms.get(ws.roomCode);
  if (!room) return;

  const member = room.members.find((m) => m.id === ws.playerId);
  if (member) {
    if (room.started) {
      member.connected = false;
      member.ws = null;
    } else {
      room.members = room.members.filter((m) => m.id !== ws.playerId);
    }
  }

  const remainingHumans = room.members.filter((m) => !m.isBot && m.connected);
  if (remainingHumans.length === 0) {
    if (room.botTimer) clearTimeout(room.botTimer);
    rooms.delete(room.code);
    return;
  }

  if (room.hostId === ws.playerId) {
    room.hostId = remainingHumans[0].id;
  }

  broadcastRoomState(room);
}

async function startServer() {
  const app = express();
  app.use(express.json());

  app.get('/api/health', (_req, res) => {
    res.json({ ok: true, activeRooms: rooms.size });
  });

  const httpServer = http.createServer(app);
  const wss = new WebSocketServer({ server: httpServer, path: '/ws' });

  wss.on('connection', (rawWs) => {
    const ws = rawWs as ClientSocket;

    ws.on('message', (raw) => {
      let data: Record<string, unknown>;
      try {
        data = JSON.parse(raw.toString());
      } catch {
        return;
      }

      const type = String(data.type || '');

      if (type === 'create_room') {
        if (ws.roomCode) removeHumanFromRoom(ws);

        const code = generateRoomCode();
        const playerId = nextPlayerId++;
        const name = String(data.name || 'Host').trim().slice(0, 20) || 'Host';
        const sessionToken =
          String(data.sessionToken || '') || `tok_${Date.now()}_${Math.random().toString(36).slice(2)}`;

        const room: Room = {
          code,
          hostId: playerId,
          settings: {
            ...defaultRoomSettings(),
            ...((data.settings as Partial<RoomSettings>) || {}),
          },
          members: [
            {
              id: playerId,
              name,
              isBot: false,
              connected: true,
              sessionToken,
              ws,
            },
          ],
          engine: null,
          started: false,
          botTimer: null,
          chat: [],
        };

        rooms.set(code, room);
        ws.roomCode = code;
        ws.playerId = playerId;
        ws.sessionToken = sessionToken;

        sendJson(ws, {
          type: 'joined_ack',
          roomCode: code,
          playerId,
          sessionToken,
        });
        broadcastRoomState(room);
        return;
      }

      if (type === 'join_room') {
        const code = String(data.roomCode || '')
          .toUpperCase()
          .trim();
        const room = rooms.get(code);
        if (!room) {
          sendJson(ws, { type: 'error', message: `Room "${code}" not found.` });
          return;
        }

        const name = String(data.name || 'Player').trim().slice(0, 20) || 'Player';
        const sessionToken =
          String(data.sessionToken || '') || `tok_${Date.now()}_${Math.random().toString(36).slice(2)}`;

        // Reconnect existing session if present
        const existing = room.members.find((m) => !m.isBot && m.sessionToken === sessionToken);
        if (existing) {
          existing.connected = true;
          existing.ws = ws;
          if (name) existing.name = name;
          ws.roomCode = code;
          ws.playerId = existing.id;
          ws.sessionToken = sessionToken;

          sendJson(ws, {
            type: 'joined_ack',
            roomCode: code,
            playerId: existing.id,
            sessionToken,
          });
          broadcastRoomState(room);
          return;
        }

        if (room.started) {
          sendJson(ws, { type: 'error', message: 'Match already in progress.' });
          return;
        }

        if (room.members.length >= 4) {
          sendJson(ws, { type: 'error', message: 'Room is full (max 4 players).' });
          return;
        }

        if (ws.roomCode && ws.roomCode !== code) {
          removeHumanFromRoom(ws);
        }

        const playerId = nextPlayerId++;
        room.members.push({
          id: playerId,
          name,
          isBot: false,
          connected: true,
          sessionToken,
          ws,
        });

        ws.roomCode = code;
        ws.playerId = playerId;
        ws.sessionToken = sessionToken;

        sendJson(ws, {
          type: 'joined_ack',
          roomCode: code,
          playerId,
          sessionToken,
        });
        broadcastRoomState(room);
        return;
      }

      if (type === 'leave_room') {
        removeHumanFromRoom(ws);
        ws.roomCode = undefined;
        ws.playerId = undefined;
        return;
      }

      if (!ws.roomCode || !ws.playerId) return;
      const room = rooms.get(ws.roomCode);
      if (!room) return;

      if (type === 'update_settings') {
        if (room.hostId !== ws.playerId || room.started) return;
        const incoming = (data.settings as Partial<RoomSettings>) || {};
        room.settings = {
          enableOpenMarket:
            incoming.enableOpenMarket ?? room.settings.enableOpenMarket,
          instantMarketRefill:
            incoming.instantMarketRefill ?? room.settings.instantMarketRefill,
          enableBlindTrade:
            incoming.enableBlindTrade ?? room.settings.enableBlindTrade,
          enableStacking:
            incoming.enableStacking ?? room.settings.enableStacking,
        };
        broadcastRoomState(room);
        return;
      }

      if (type === 'add_bot') {
        if (room.hostId !== ws.playerId || room.started) return;
        if (room.members.length >= 4) return;
        const botNum = room.members.filter((m) => m.isBot).length + 1;
        room.members.push({
          id: nextPlayerId++,
          name: `Bot ${botNum}`,
          isBot: true,
          connected: true,
          sessionToken: '',
          ws: null,
        });
        broadcastRoomState(room);
        return;
      }

      if (type === 'remove_bot') {
        if (room.hostId !== ws.playerId || room.started) return;
        const botId = Number(data.botId);
        room.members = room.members.filter((m) => !(m.isBot && m.id === botId));
        broadcastRoomState(room);
        return;
      }

      if (type === 'start_game') {
        if (room.hostId !== ws.playerId) return;
        if (room.members.length < 2) {
          sendJson(ws, { type: 'error', message: 'Need at least 2 players (or add a Bot) to start.' });
          return;
        }
        room.engine = new GameEngine(room.settings);
        room.engine.setupGame(
          room.members.map((m) => ({
            id: m.id,
            name: m.name,
            isBot: m.isBot,
          }))
        );
        room.started = true;
        broadcastRoomState(room);
        scheduleBotIfNeeded(room);
        return;
      }

      if (type === 'return_to_lobby') {
        if (room.hostId !== ws.playerId) return;
        if (room.botTimer) {
          clearTimeout(room.botTimer);
          room.botTimer = null;
        }
        room.started = false;
        room.engine = null;
        broadcastRoomState(room);
        return;
      }

      if (type === 'chat') {
        const sender = room.members.find((m) => m.id === ws.playerId);
        const text = String(data.text || '').trim().slice(0, 160);
        if (!sender || !text) return;
        room.chat.push({
          id: `chat_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
          senderId: sender.id,
          senderName: sender.name,
          text,
          timestamp: Date.now(),
        });
        if (room.chat.length > 50) room.chat = room.chat.slice(-50);
        broadcastRoomState(room);
        return;
      }

      if (type === 'game_action') {
        if (!room.started || !room.engine) return;
        const engine = room.engine;
        const action = String(data.action || '');
        const pid = ws.playerId;

        let result: { success: boolean; reason?: string } = { success: false, reason: 'Unknown action' };

        if (action === 'play_card') {
          result = engine.playCard(
            pid,
            String(data.cardId || ''),
            Number(data.chosenColor || 1) as CardColor
          );
        } else if (action === 'draw_market') {
          result = engine.drawMarketCard(pid, Number(data.tableIndex ?? 0));
        } else if (action === 'pass_turn') {
          result = engine.passTurn(pid);
        } else if (action === 'call_uno') {
          result = engine.callUno(pid);
        } else if (action === 'request_trade') {
          result = engine.requestTrade(
            pid,
            Number(data.toId),
            String(data.cardId || '')
          );
        } else if (action === 'respond_trade') {
          result = engine.respondTrade(
            pid,
            Boolean(data.accept),
            String(data.cardId || '')
          );
        }

        if (!result.success && result.reason) {
          sendJson(ws, { type: 'action_error', message: result.reason });
          return;
        }

        broadcastRoomState(room);
        scheduleBotIfNeeded(room);
      }
    });

    ws.on('close', () => {
      removeHumanFromRoom(ws);
    });
  });

  if (process.env.NODE_ENV !== 'production') {
    const { createServer: createViteServer } = await import('vite');
    const vite = await createViteServer({
      server: { middlewareMode: true },
      appType: 'spa',
    });
    app.use(vite.middlewares);
  } else {
    const distDir = path.join(__dirname, 'dist');
    app.use(express.static(distDir));
    app.get('*', (_req, res) => {
      res.sendFile(path.join(distDir, 'index.html'));
    });
  }

  httpServer.listen(PORT, HOST, () => {
    console.log(`Uno_Undete server listening on http://${HOST}:${PORT}`);
  });
}

startServer().catch((err) => {
  console.error('Failed to start server:', err);
  process.exit(1);
});
