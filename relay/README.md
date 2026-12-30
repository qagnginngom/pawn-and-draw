# Pawn & Draw — WebSocket Relay Server

Server trung gian gọn nhẹ giúp 2 người chơi ở **khác mạng Wi-Fi / 4G** (và bản **Web HTML5**) chơi Online với nhau bằng **mã phòng 5 ký tự**.

## Chạy thử local

```bash
cd relay
npm install
npm start
```

Server chạy mặc định tại:
- HTTP health check: `http://127.0.0.1:8080/health` (trả `200 OK`)
- WebSocket endpoint: `ws://127.0.0.1:8080`

## Deploy lên cloud (Render / Fly.io / Railway)

- Start command: `npm start`
- Biến môi trường cổng: tự dùng `process.env.PORT || 8080`
- Sau khi deploy xong, copy domain dạng **`wss://<ten-service>.onrender.com`** và dán vào hằng số `RELAY_URL` trong file `res://scripts/ws_relay.gd`.
