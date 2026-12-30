"use strict";

const http = require("http");
const WebSocket = require("ws");

const PORT = Number(process.env.PORT) || 8080;
const MAX_PAYLOAD_BYTES = 32 * 1024; // 32 KB limit per packet
const HEARTBEAT_INTERVAL_MS = 25000;
const ROOM_WAIT_TIMEOUT_MS = 30000; // Open room stays listed & joinable for at most 30s
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // Excludes confusing O, 0, I, 1
const CODE_LENGTH = 5;

/** @type {Map<string, { host: WebSocket | null, guest: WebSocket | null, createdAt: number, expiresAt: number | null, expireTimer: NodeJS.Timeout | null }>} */
const rooms = new Map();

function getOpenRoomsList() {
  const now = Date.now();
  const list = [];
  for (const [code, room] of rooms.entries()) {
    if (
      room.host &&
      room.host.readyState === WebSocket.OPEN &&
      !room.guest &&
      room.expiresAt &&
      room.expiresAt > now
    ) {
      const remainingSec = Math.max(1, Math.ceil((room.expiresAt - now) / 1000));
      list.push({ code, remainingSec });
    }
  }
  list.sort((a, b) => b.remainingSec - a.remainingSec);
  return list;
}

function generateRoomCode() {
  for (let attempt = 0; attempt < 100; attempt++) {
    let code = "";
    for (let i = 0; i < CODE_LENGTH; i++) {
      code += CODE_ALPHABET.charAt(Math.floor(Math.random() * CODE_ALPHABET.length));
    }
    if (!rooms.has(code)) {
      return code;
    }
  }
  return Date.now().toString(36).slice(-6).toUpperCase();
}

function sendJson(ws, obj) {
  if (ws && ws.readyState === WebSocket.OPEN) {
    try {
      ws.send(JSON.stringify(obj));
    } catch (err) {
      console.error("[RELAY] send error:", err.message);
    }
  }
}

function cleanupSocketRoom(ws) {
  const code = ws._roomCode;
  if (!code) {
    return;
  }
  const room = rooms.get(code);
  ws._roomCode = null;
  ws._role = null;
  if (!room) {
    return;
  }

  let other = null;
  if (room.host === ws) {
    room.host = null;
    other = room.guest;
  } else if (room.guest === ws) {
    room.guest = null;
    other = room.host;
  }

  if (other && other.readyState === WebSocket.OPEN) {
    sendJson(other, { type: "peer_left", code });
  }

  if (!room.host && !room.guest) {
    if (room.expireTimer) {
      clearTimeout(room.expireTimer);
      room.expireTimer = null;
    }
    rooms.delete(code);
    console.log(`[RELAY] Room ${code} deleted (empty). Active rooms: ${rooms.size}`);
  } else if (!room.host && room.guest) {
    // Host left: close out room cleanly so guest returns to lobby
    if (room.expireTimer) {
      clearTimeout(room.expireTimer);
      room.expireTimer = null;
    }
    room.guest._roomCode = null;
    room.guest._role = null;
    rooms.delete(code);
    console.log(`[RELAY] Room ${code} closed (host left). Active rooms: ${rooms.size}`);
  }
}

// HTTP server for cloud health-checks & public open-rooms listing
const server = http.createServer((req, res) => {
  const url = (req.url || "/").split("?")[0];
  const corsHeaders = {
    "Content-Type": "application/json; charset=utf-8",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, OPTIONS",
    "Cache-Control": "no-store",
  };
  if (req.method === "OPTIONS") {
    res.writeHead(204, corsHeaders);
    res.end();
    return;
  }
  if (url === "/" || url === "/health") {
    res.writeHead(200, corsHeaders);
    res.end(JSON.stringify({ ok: true, service: "pawn-and-draw-relay", rooms: rooms.size, openRooms: getOpenRoomsList().length }));
    return;
  }
  if (url === "/rooms") {
    res.writeHead(200, corsHeaders);
    res.end(JSON.stringify({ ok: true, ttlSec: Math.round(ROOM_WAIT_TIMEOUT_MS / 1000), rooms: getOpenRoomsList() }));
    return;
  }
  res.writeHead(404, corsHeaders);
  res.end(JSON.stringify({ ok: false, error: "Not found" }));
});

const wss = new WebSocket.Server({ server, maxPayload: MAX_PAYLOAD_BYTES });

wss.on("connection", (ws) => {
  ws.isAlive = true;
  ws._roomCode = null;
  ws._role = null;

  ws.on("pong", () => {
    ws.isAlive = true;
  });

  ws.on("message", (raw) => {
    if (raw.length > MAX_PAYLOAD_BYTES) {
      sendJson(ws, { type: "error", code: "PAYLOAD_TOO_LARGE", message: "Gói tin quá lớn." });
      return;
    }

    let msg = null;
    try {
      msg = JSON.parse(raw.toString("utf8"));
    } catch (_err) {
      sendJson(ws, { type: "error", code: "BAD_JSON", message: "Dữ liệu JSON không hợp lệ." });
      return;
    }

    if (!msg || typeof msg !== "object" || typeof msg.type !== "string") {
      sendJson(ws, { type: "error", code: "BAD_MESSAGE", message: "Thiếu trường 'type'." });
      return;
    }

    switch (msg.type) {
      case "create_room": {
        cleanupSocketRoom(ws);
        const code = generateRoomCode();
        const now = Date.now();
        const expiresAt = now + ROOM_WAIT_TIMEOUT_MS;
        const roomObj = { host: ws, guest: null, createdAt: now, expiresAt, expireTimer: null };
        roomObj.expireTimer = setTimeout(() => {
          const current = rooms.get(code);
          if (!current || current.guest) {
            return;
          }
          if (current.host && current.host.readyState === WebSocket.OPEN) {
            current.host._roomCode = null;
            current.host._role = null;
            sendJson(current.host, {
              type: "room_expired",
              code,
              message: "Phòng đã hết 30 giây chờ đối thủ.",
            });
          }
          rooms.delete(code);
          console.log(`[RELAY] Room ${code} expired after ${ROOM_WAIT_TIMEOUT_MS / 1000}s. Active rooms: ${rooms.size}`);
        }, ROOM_WAIT_TIMEOUT_MS);
        rooms.set(code, roomObj);
        ws._roomCode = code;
        ws._role = "host";
        sendJson(ws, { type: "room_created", code, ttlSec: Math.round(ROOM_WAIT_TIMEOUT_MS / 1000) });
        console.log(`[RELAY] Room ${code} created (30s wait). Active rooms: ${rooms.size}`);
        break;
      }

      case "list_rooms": {
        sendJson(ws, { type: "room_list", rooms: getOpenRoomsList() });
        break;
      }

      case "join_room": {
        const rawCode = typeof msg.code === "string" ? msg.code.trim().toUpperCase() : "";
        if (rawCode.length < 4 || rawCode.length > 6) {
          sendJson(ws, { type: "error", code: "INVALID_CODE", message: "Mã phòng phải gồm 4–6 ký tự." });
          return;
        }
        const room = rooms.get(rawCode);
        if (!room || !room.host || room.host.readyState !== WebSocket.OPEN) {
          sendJson(ws, { type: "error", code: "ROOM_NOT_FOUND", message: `Không tìm thấy phòng '${rawCode}'.` });
          return;
        }
        if (room.guest && room.guest.readyState === WebSocket.OPEN) {
          sendJson(ws, { type: "error", code: "ROOM_FULL", message: `Phòng '${rawCode}' đã đủ 2 người.` });
          return;
        }
        cleanupSocketRoom(ws);
        if (room.expireTimer) {
          clearTimeout(room.expireTimer);
          room.expireTimer = null;
        }
        room.expiresAt = null;
        room.guest = ws;
        ws._roomCode = rawCode;
        ws._role = "guest";
        sendJson(ws, { type: "room_joined", code: rawCode });
        sendJson(room.host, { type: "peer_joined", code: rawCode });
        console.log(`[RELAY] Guest joined room ${rawCode}.`);
        break;
      }

      case "relay": {
        const code = ws._roomCode;
        if (!code) {
          return;
        }
        const room = rooms.get(code);
        if (!room) {
          return;
        }
        const target = ws._role === "host" ? room.guest : room.host;
        if (target && target.readyState === WebSocket.OPEN) {
          sendJson(target, { type: "relay", payload: msg.payload });
        }
        break;
      }

      case "leave_room": {
        cleanupSocketRoom(ws);
        break;
      }

      case "ping": {
        sendJson(ws, { type: "pong" });
        break;
      }

      default:
        sendJson(ws, { type: "error", code: "UNKNOWN_TYPE", message: `Lệnh không hợp lệ: ${msg.type}` });
        break;
    }
  });

  ws.on("close", () => {
    cleanupSocketRoom(ws);
  });

  ws.on("error", (err) => {
    console.error("[RELAY] socket error:", err.message);
    cleanupSocketRoom(ws);
  });
});

// Heartbeat ping/pong to keep idle cloud connections alive
const heartbeat = setInterval(() => {
  wss.clients.forEach((ws) => {
    if (ws.isAlive === false) {
      cleanupSocketRoom(ws);
      return ws.terminate();
    }
    ws.isAlive = false;
    try {
      ws.ping();
    } catch (_err) {
      // ignore
    }
  });
}, HEARTBEAT_INTERVAL_MS);

wss.on("close", () => {
  clearInterval(heartbeat);
});

server.listen(PORT, () => {
  console.log(`[RELAY] Pawn & Draw relay server listening on http://localhost:${PORT} (ws://localhost:${PORT})`);
});
