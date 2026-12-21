/**
 * Zero-Cost P2P Multiplayer using PeerJS (WebRTC DataChannel).
 * Host (side 0) is authoritative; Guest (side 1) sends actions and syncs state snapshots.
 */

export function generateRoomCode() {
  const num = Math.floor(1000 + Math.random() * 9000);
  return `COBAI-${num}`;
}

export class P2PClient {
  constructor({ onStatus, onOpen, onMessage, onClose, onError }) {
    this.onStatus = onStatus || (() => {});
    this.onOpen = onOpen || (() => {});
    this.onMessage = onMessage || (() => {});
    this.onClose = onClose || (() => {});
    this.onError = onError || (() => {});
    this.peer = null;
    this.conn = null;
    this.isHost = false;
    this.roomId = null;
  }

  _ensurePeerLib() {
    if (typeof window.Peer !== 'function') {
      throw new Error('Không tải được thư viện PeerJS (kiểm tra kết nối mạng).');
    }
  }

  hostRoom(roomId) {
    this._ensurePeerLib();
    this.close();
    this.isHost = true;
    this.roomId = roomId || generateRoomCode();
    this.onStatus('Đang tạo phòng P2P...');

    this.peer = new window.Peer(this.roomId);
    this.peer.on('open', (id) => {
      this.roomId = id;
      this.onStatus(`Phòng ${id} đã sẵn sàng! Đang chờ đối thủ vào...`);
    });
    this.peer.on('connection', (conn) => {
      if (this.conn) {
        conn.close();
        return;
      }
      this._attachConn(conn);
    });
    this.peer.on('error', (err) => {
      this.onError(err?.message || 'Lỗi kết nối P2P.');
    });
  }

  joinRoom(roomId) {
    this._ensurePeerLib();
    this.close();
    this.isHost = false;
    this.roomId = roomId.trim().toUpperCase();
    this.onStatus(`Đang kết nối tới phòng ${this.roomId}...`);

    this.peer = new window.Peer();
    this.peer.on('open', () => {
      const conn = this.peer.connect(this.roomId, { reliable: true });
      this._attachConn(conn);
    });
    this.peer.on('error', (err) => {
      this.onError(err?.message || 'Không tìm thấy phòng hoặc lỗi kết nối.');
    });
  }

  _attachConn(conn) {
    this.conn = conn;
    conn.on('open', () => {
      this.onStatus('Đã kết nối P2P thành công!');
      this.onOpen();
    });
    conn.on('data', (data) => {
      this.onMessage(data);
    });
    conn.on('close', () => {
      this.onClose();
    });
    conn.on('error', (err) => {
      this.onError(err?.message || 'Lỗi truyền dữ liệu P2P.');
    });
  }

  send(payload) {
    if (this.conn && this.conn.open) {
      this.conn.send(payload);
    }
  }

  close() {
    try {
      if (this.conn) this.conn.close();
      if (this.peer) this.peer.destroy();
    } catch {
      // ignore cleanup errors
    }
    this.conn = null;
    this.peer = null;
  }
}
