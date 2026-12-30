"use strict";

const http = require("http");
const WebSocket = require("ws");

const PORT = Number(process.env.PORT) || 8080;
const MAX_PAYLOAD_BYTES = 32 * 1024; // 32 KB limit per packet
const HEARTBEAT_INTERVAL_MS = 25000;
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // Excludes confusing O, 0, I, 1
const CODE_LENGTH = 5;

/** @type {Map<string, { host: WebSocket | null, guest: WebSocket | null }>} */
const rooms = new Map();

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
    rooms.delete(code);
    console.log(`[RELAY] Room ${code} deleted (empty). Active rooms: ${rooms.size}`);
  } else if (!room.host && room.guest) {
    // Host left: close out room cleanly so guest returns to lobby
    room.guest._roomCode = null;
    room.guest._role = null;
    rooms.delete(code);
    console.log(`[RELAY] Room ${code} closed (host left). Active rooms: ${rooms.size}`);
  }
}

// HTTP server for cloud health-checks (Render, Fly.io, Railway, etc.)
const server = http.createServer((req, res) => {
  const url = (req.url || "/").split("?")[0];
  if (url === "/" || url === "/health") {
    res.writeHead(200, { "Content-Type": "application/json; charset=utf-8" });
    res.end(JSON.stringify({ ok: true, service: "pawn-and-draw-relay", rooms: rooms.size }));
    return;
  }
  res.writeHead(404, { "Content-Type": "application/json; charset=utf-8" });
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
        rooms.set(code, { host: ws, guest: null });
        ws._roomCode = code;
        ws._role = "host";
        sendJson(ws, { type: "room_created", code });
        console.log(`[RELAY] Room ${code} created. Active rooms: ${rooms.size}`);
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
