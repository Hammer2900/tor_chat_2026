#!/usr/bin/env bash
# Torch - Encrypted Tor Chat
# MIT License (c) 2026 here_forawhile
#
# Usage:
#   chmod +x torch.sh
#   ./torch.sh
#
# Dependencies are auto-installed on first run.
# Supports Termux (Android) and standard Linux (apt, pacman, dnf, zypper, yum).

# --- Configuration ---
# Resolve the directory the script lives in (works with symlinks too)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Auto-organize into torch/ folder on first run ---
if [ "$(basename "$SCRIPT_DIR")" != "torch" ]; then
    TORCH_DIR="$SCRIPT_DIR/torch"
    mkdir -p "$TORCH_DIR"
    cp "${BASH_SOURCE[0]}" "$TORCH_DIR/torch.sh"
    chmod +x "$TORCH_DIR/torch.sh"
    # Copy companion files if they exist
    [ -f "$SCRIPT_DIR/README.md" ] && cp "$SCRIPT_DIR/README.md" "$TORCH_DIR/"
    [ -f "$SCRIPT_DIR/LICENSE" ] && cp "$SCRIPT_DIR/LICENSE" "$TORCH_DIR/"
    echo -e "\033[0;32m[+] Torch installed to: $TORCH_DIR\033[0m"
    echo -e "\033[1;33m[*] Launching from torch/ folder...\033[0m"
    exec "$TORCH_DIR/torch.sh" "$@"
fi

APP_DIR="$SCRIPT_DIR"
TOR_DIR="$APP_DIR/tor_data"
HS_DIR="$APP_DIR/hidden_service"
LOG_DIR="$APP_DIR/logs"
PIDS_DIR="$APP_DIR/pids"
PY_SERVER="$APP_DIR/server.py"
PY_CLIENT="$APP_DIR/client.py"
TORRC="$APP_DIR/torrc"

# Ports
SERVER_PORT=9001
TOR_SOCKS_PORT=9050
TOR_CONTROL_PORT=9051

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

# --- setup ---
mkdir -p "$APP_DIR" "$TOR_DIR" "$LOG_DIR" "$PIDS_DIR"
mkdir -p -m 700 "$HS_DIR"  # Tor requires 0700 on hidden service dir
chmod 700 "$HS_DIR"         # Ensure correct perms even if dir already existed

check_deps() {
    # Define required binaries
    local required_bins=("tor" "python3" "sox" "lsof")
    local missing_bins=()
    
    # Check binaries
    for p in "${required_bins[@]}"; do
        if ! command -v "$p" >/dev/null 2>&1; then missing_bins+=("$p"); fi
    done

    # Check Python Cryptography (only if python3 exists)
    local crypto_missing=0
    if command -v python3 >/dev/null 2>&1; then
        if ! python3 -c "import cryptography" >/dev/null 2>&1; then crypto_missing=1; fi
    else
        crypto_missing=1
    fi

    # --- Scenario A: Termux Auto-Install (pkg) ---
    if [ -n "$TERMUX_VERSION" ] || command -v pkg >/dev/null 2>&1; then
        if [ ${#missing_bins[@]} -ne 0 ] || [ $crypto_missing -eq 1 ]; then
            echo -e "${BLUE}[*] Termux detected. Auto-installing dependencies...${NC}"
            if [ ${#missing_bins[@]} -ne 0 ]; then
                # Fix package names for Termux
                pkg update -y
                for p in "${missing_bins[@]}"; do
                    if [ "$p" == "python3" ]; then pkg install -y python;
                    elif [ "$p" == "lsof" ]; then pkg install -y lsof; # sometimes separate
                    else pkg install -y "$p"; fi
                done
                pkg install -y ncurses-utils # Extra utility often needed
            fi
            if [ $crypto_missing -eq 1 ]; then
                echo -e "${BLUE}[*] Installing Python Cryptography...${NC}"
                pkg install -y python-cryptography || pip install cryptography
            fi
            clear
        fi

    # --- Scenario B: Standard Linux (Auto-Install) ---
    else
        if [ ${#missing_bins[@]} -ne 0 ] || [ $crypto_missing -eq 1 ]; then
            echo -e "${BLUE}[*] Missing dependencies detected on Standard Linux.${NC}"
            
            # Detect Package Manager
            if command -v apt >/dev/null 2>&1; then
                PKG_MGR="apt"
                INSTALL_CMD="sudo apt install -y"
                PKG_NAMES="${missing_bins[@]} python3-pip"
                # Fix package names for apt if needed
                PKG_NAMES=${PKG_NAMES/python3/python3} # usually python3 is correct
                PKG_NAMES=${PKG_NAMES/lsof/lsof}
                PKG_NAMES=${PKG_NAMES/tor/tor}
                PKG_NAMES=${PKG_NAMES/sox/sox}
            elif command -v pacman >/dev/null 2>&1; then
                PKG_MGR="pacman"
                INSTALL_CMD="sudo pacman -S --noconfirm"
                PKG_NAMES="${missing_bins[@]} python-pip" # Arch usually uses python-pip
                PKG_NAMES=${PKG_NAMES/python3/python} # Arch uses python for python3
            elif command -v dnf >/dev/null 2>&1; then
                PKG_MGR="dnf"
                INSTALL_CMD="sudo dnf install -y"
                PKG_NAMES="${missing_bins[@]} python3-pip"
            elif command -v zypper >/dev/null 2>&1; then
                PKG_MGR="zypper"
                INSTALL_CMD="sudo zypper install -y"
                PKG_NAMES="${missing_bins[@]} python3-pip"
            elif command -v yum >/dev/null 2>&1; then
                PKG_MGR="yum"
                INSTALL_CMD="sudo yum install -y"
                PKG_NAMES="${missing_bins[@]} python3-pip"
            else
                echo -e "${RED}[!] Could not detect a supported package manager (apt, pacman, dnf, zypper, yum).${NC}"
                echo -e "Please manually install: ${missing_bins[*]} python3-pip and ensure 'cryptography' python lib is installed."
                exit 1
            fi

            if [ ${#missing_bins[@]} -ne 0 ]; then
                echo -e "${BLUE}[*] Detected package manager: $PKG_MGR${NC}"
                echo -e "${BLUE}[*] Installing system dependencies...${NC}"
                echo -e "${YELLOW}$INSTALL_CMD $PKG_NAMES${NC}"
                $INSTALL_CMD $PKG_NAMES
            fi

            if [ $crypto_missing -eq 1 ]; then
                echo -e "${BLUE}[*] Installing Python Cryptography library...${NC}"
                # Ensure pip is available now (should be installed above if it was missing)
                if command -v pip3 >/dev/null 2>&1; then
                    pip3 install cryptography
                elif command -v pip >/dev/null 2>&1; then
                    pip install cryptography
                else
                    echo -e "${RED}[!] pip not found. Cannot install cryptography.${NC}"
                    echo -e "Please install 'cryptography' manually (e.g., 'pip3 install cryptography' or via system package)."
                    exit 1
                fi
            fi
            
            echo -e "${GREEN}[+] Dependencies installed successfully.${NC}"
        fi
    fi
}

stop_all() {
    echo -e "${BLUE}[*] Stopping services...${NC}"
    
    # Suppress bash "Killed" job notifications
    set +m 2>/dev/null

    # Kill by PID files
    if [ -f "$PIDS_DIR/server.pid" ]; then
        local spid=$(cat "$PIDS_DIR/server.pid" 2>/dev/null)
        kill -9 "$spid" 2>/dev/null; wait "$spid" 2>/dev/null
    fi
    if [ -f "$PIDS_DIR/tor.pid" ]; then
        local tpid=$(cat "$PIDS_DIR/tor.pid" 2>/dev/null)
        kill -9 "$tpid" 2>/dev/null; wait "$tpid" 2>/dev/null
    fi
    
    # Kill by process name matches
    pkill -9 -f "$PY_SERVER" 2>/dev/null || true
    pkill -9 -f "tor -f $TORRC" 2>/dev/null || true
    
    # Kill by active ports (catch-all)
    if command -v lsof >/dev/null; then
        lsof -t -i:$SERVER_PORT -i:$TOR_SOCKS_PORT 2>/dev/null | xargs -r kill -9 2>/dev/null || true
    fi
    
    # Cleanup
    rm -f "$PIDS_DIR/tor.pid" "$PIDS_DIR/server.pid"
    
    # Re-enable job control
    set -m 2>/dev/null
    
    echo -e "${GREEN}[+] All processes terminated.${NC}"
}

uninstall() {
    echo -e "${RED}[WARNING] This will DELETE all configuration, keys, and history.${NC}"
    echo -e "${YELLOW}[INFO] README.md, LICENSE, and torch.sh will be preserved.${NC}"
    read -p "Are you sure? (y/n): " CONFIRM
    if [ "$CONFIRM" == "y" ]; then
        stop_all
        # Remove generated directories
        rm -rf "$TOR_DIR" "$HS_DIR" "$LOG_DIR" "$PIDS_DIR"
        # Remove generated files
        rm -f "$PY_SERVER" "$PY_CLIENT" "$TORRC"
        echo -e "${GREEN}[+] Uninstalled successfully. README.md, LICENSE, and torch.sh preserved.${NC}"
        exit 0
    else
        echo "Aborted."
    fi
}

cleanup() {
    stty sane
}
trap cleanup SIGINT SIGTERM

# --- Tor ---
start_tor() {
    echo -e "${BLUE}[*] Configuring Tor...${NC}"
    cat > "$TORRC" <<_EOF_
DataDirectory $TOR_DIR
SocksPort $TOR_SOCKS_PORT
ControlPort $TOR_CONTROL_PORT
CookieAuthentication 1
HiddenServiceDir $HS_DIR
HiddenServiceVersion 3
HiddenServicePort $SERVER_PORT 127.0.0.1:$SERVER_PORT
Log notice file $LOG_DIR/tor.log
PidFile $PIDS_DIR/tor.pid
RunAsDaemon 1
_EOF_

    # Check if OUR specific Tor instance is running
    if pgrep -f "tor -f $TORRC" >/dev/null 2>&1; then
        echo -e "${GREEN}[+] Tor already running.${NC}"
        return 0
    fi

    echo -e "${BLUE}[*] Starting Private Tor Instance...${NC}"
    rm -f "$LOG_DIR/tor.log"
    touch "$LOG_DIR/tor.log"

    # Launch Tor (RunAsDaemon=1 means it forks; tor writes its own PID via PidFile)
    if ! tor -f "$TORRC" > /dev/null 2>&1; then
        echo -e "${RED}[!] Tor failed to start. Check $LOG_DIR/tor.log${NC}"
        cat "$LOG_DIR/tor.log" 2>/dev/null | tail -20
        return 1
    fi

    echo -e "${YELLOW}[INFO] Initializing Tor Circuit...${NC}"

    for i in {1..60}; do
        if grep -q "Bootstrapped 100%" "$LOG_DIR/tor.log" 2>/dev/null; then
            clear
            echo -e "${GREEN}[+] Tor Connected!${NC}"
            return 0
        fi

        STATUS=$(grep "Bootstrapped" "$LOG_DIR/tor.log" 2>/dev/null | tail -n 1)
        if [ -n "$STATUS" ]; then
            STATUS_SHORT=$(echo "$STATUS" | cut -c 1-70)
            echo -ne "\r${YELLOW}[>] $STATUS_SHORT${NC}\033[K"
        else
            echo -ne "\r${YELLOW}[>] Waiting for logs... ($i)${NC}\033[K"
        fi
        sleep 1
    done

    # Tor is still running but hasn't finished bootstrapping (common on first install)
    if pgrep -f "tor -f $TORRC" > /dev/null 2>&1; then
        echo -e "\n${YELLOW}[*] Tor still starting (first run can be slow). Waiting longer...${NC}"
        for i in {1..60}; do
            if grep -q "Bootstrapped 100%" "$LOG_DIR/tor.log" 2>/dev/null; then
                clear
                echo -e "${GREEN}[+] Tor Connected!${NC}"
                return 0
            fi
            STATUS=$(grep "Bootstrapped" "$LOG_DIR/tor.log" 2>/dev/null | tail -n 1)
            if [ -n "$STATUS" ]; then
                STATUS_SHORT=$(echo "$STATUS" | cut -c 1-70)
                echo -ne "\r${YELLOW}[>] $STATUS_SHORT${NC}\033[K"
            fi
            sleep 1
        done
    fi

    echo -e "\n${RED}[!] Tor Timeout. Check $LOG_DIR/tor.log${NC}"
    return 1
}

# --- Python Server ---
write_server() {
cat > "$PY_SERVER" <<'_PYTHON_EOF_'
import socket, threading, sys, time, collections

HOST = '127.0.0.1'
PORT = int(sys.argv[1])
clients = {} 
history = collections.deque(maxlen=100)
lock = threading.Lock()

def unique_nick(desired, exclude_conn=None):
    """Return a unique nickname, appending 2,3,4... if taken."""
    with lock:
        taken = {n for c, n in clients.items() if c != exclude_conn}
    if desired not in taken:
        return desired
    i = 2
    while f"{desired}{i}" in taken:
        i += 1
    return f"{desired}{i}"

def broadcast_user_list():
    with lock:
        users = [n for n in clients.values()]
        msg = f"__USERS__:{','.join(users)}"
        for c in clients:
            try: c.sendall(msg.encode() + b"\n")
            except: pass

def broadcast(msg, sender_conn=None):
    with lock:
        dead = []
        for c in clients:
            if c == sender_conn: continue
            try: c.sendall(msg + b"\n")
            except: dead.append(c)
        for d in dead: remove(d)

def remove(conn):
    nick = "Anon"
    with lock:
        if conn in clients:
            nick = clients[conn]
            del clients[conn]
    try: conn.close()
    except: pass
    broadcast(f"** {nick} left **".encode())
    broadcast_user_list()

def handle(conn, addr):
    conn.settimeout(None)
    nick = "Anon"
    try:
        conn.send(b"__WELCOME__\n")
        data = conn.recv(1024).strip()
        if data.startswith(b"NICK:"):
            nick = data.decode().split(":",1)[1]
        
        nick = unique_nick(nick)
        with lock: clients[conn] = nick
        # Tell the client what their actual nick is (may have been adjusted)
        try: conn.sendall(f"__NICK_SET__:{nick}\n".encode())
        except: pass
        broadcast(f"** {nick} joined **".encode())
        broadcast_user_list()

        with lock:
            for msg in history:
                try: conn.sendall(msg + b"\n")
                except: pass

        buf = b""
        while True:
            data = conn.recv(4096)
            if not data: break
            buf += data
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                line = line.strip()
                if not line: continue
                try:
                    decoded = line.decode('utf-8', errors='ignore')
                    if decoded.startswith("__NICK_UPDATE__:"):
                        new_nick = unique_nick(decoded.split(":",1)[1], exclude_conn=conn)
                        old_nick = nick
                        with lock: clients[conn] = new_nick
                        nick = new_nick
                        try: conn.sendall(f"__NICK_SET__:{nick}\n".encode())
                        except: pass
                        broadcast(f"** {old_nick} is now {new_nick} **".encode())
                        broadcast_user_list()
                        continue
                    if decoded.startswith("ENC:"):
                        with lock:
                            history.append(line)
                except: pass
                broadcast(line, conn)
    except: pass
    finally: remove(conn)

def main():
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind((HOST, PORT))
    s.listen()
    while True:
        conn, addr = s.accept()
        threading.Thread(target=handle, args=(conn, addr), daemon=True).start()

if __name__ == "__main__": main()
_PYTHON_EOF_
}

# --- Python Client ---
write_client() {
cat > "$PY_CLIENT" <<'_PYTHON_EOF_'
import socket, threading, sys, os, time, struct, curses, queue
try:
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC
    HAS_CRYPTO = True
except ImportError:
    HAS_CRYPTO = False

SOCKS_HOST = '127.0.0.1'
SOCKS_PORT = 9050
ONION = sys.argv[1]
PASSWORD = sys.argv[2]
NICKNAME = sys.argv[3]

msg_queue = queue.Queue()
user_list = []
running = True
sock = None
connection_state = 0 # 0=Connecting, 1=Connected, -1=Failed

def derive_key(password):
    if not HAS_CRYPTO: return None
    salt = b'torch_chat_salt_v2' 
    kdf = PBKDF2HMAC(algorithm=hashes.SHA256(), length=32, salt=salt, iterations=100000)
    return kdf.derive(password.encode())

KEY = derive_key(PASSWORD) if (PASSWORD != "-" and HAS_CRYPTO) else None
aesgcm = AESGCM(KEY) if KEY else None

def encrypt(msg):
    if not aesgcm: return msg.encode()
    nonce = os.urandom(12)
    ct = aesgcm.encrypt(nonce, msg.encode(), None)
    return f"ENC:{nonce.hex()}:{ct.hex()}".encode()

def decrypt(blob):
    if not aesgcm or not blob.startswith(b"ENC:"): return blob.decode(errors='ignore')
    try:
        parts = blob.decode().split(":")
        nonce = bytes.fromhex(parts[1])
        ct = bytes.fromhex(parts[2])
        return aesgcm.decrypt(nonce, ct, None).decode()
    except: return "[Decryption Failed]"

def connect_socks(onion, port):
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.connect((SOCKS_HOST, SOCKS_PORT))
        s.sendall(b'\x05\x01\x00')
        if s.recv(2) != b'\x05\x00': return None
        s.sendall(b'\x05\x01\x00\x03' + bytes([len(onion)]) + onion.encode() + struct.pack("!H", port))
        resp = s.recv(4)
        if resp[1] != 0x00: return None
        addr_len = 4 if resp[3] == 0x01 else (s.recv(1)[0] if resp[3] == 0x03 else 16)
        s.recv(addr_len + 2)
        return s
    except: return None

def listen(s):
    global user_list, running, connection_state, NICKNAME
    while running:
        try:
            data = s.recv(4096)
            if not data: break
            for line in data.split(b'\n'):
                line = line.strip()
                if not line: continue
                if line.startswith(b"__USERS__:"):
                    user_list = line.decode().split(":",1)[1].split(",")
                    continue
                if line.startswith(b"__NICK_SET__:"):
                    new_nick = line.decode().split(":",1)[1]
                    if new_nick != NICKNAME:
                        msg_queue.put(("SYS", f"[SERVER] Nick adjusted to: {new_nick}"))
                    NICKNAME = new_nick
                    continue
                if line == b"__WELCOME__":
                    msg_queue.put(("SERVER", "--------------------------------------------------"))
                    msg_queue.put(("SERVER", " Welcome to Torch!"))
                    msg_queue.put(("SERVER", "--------------------------------------------------"))
                    msg_queue.put(("SERVER", " COMMANDS:"))
                    msg_queue.put(("SERVER", "   /help             - Show this list"))
                    msg_queue.put(("SERVER", "   /hide             - Toggle hidden/garbage msgs"))
                    msg_queue.put(("SERVER", "   /changeroom [pw]  - Switch room (key)"))
                    msg_queue.put(("SERVER", "   /changenick [nm]  - Change nickname"))
                    msg_queue.put(("SERVER", "   /quit             - Exit chat"))
                    msg_queue.put(("SERVER", "--------------------------------------------------"))
                    continue
                try:
                    if line.startswith(b"ENC:"):
                        dec = decrypt(line)
                        msg_queue.put(("MSG", dec))
                    else:
                        msg_queue.put(("MSG", line.decode(errors='ignore')))
                except: pass
        except: break
    connection_state = -1 # Disconnected
    msg_queue.put(("SYS", "Disconnected."))

def background_connector():
    global sock, connection_state
    for i in range(20):
        if not running: return
        sock = connect_socks(ONION, 9001)
        if sock:
            connection_state = 1
            sock.sendall(f"NICK:{NICKNAME}".encode())
            listen(sock)
            return
        time.sleep(3)
    connection_state = -1

def tui(stdscr):
    global running, NICKNAME, sock, KEY, aesgcm, connection_state
    curses.start_color()
    curses.use_default_colors()
    curses.init_pair(1, curses.COLOR_GREEN, -1) 
    curses.init_pair(2, curses.COLOR_CYAN, -1)
    curses.init_pair(3, curses.COLOR_YELLOW, -1)
    curses.init_pair(4, curses.COLOR_RED, -1)
    
    stdscr.nodelay(True)
    stdscr.keypad(True)
    curses.mousemask(0)
    curses.curs_set(0)
    # Disable ALL terminal mouse tracking modes (wheel, click, motion)
    import sys
    sys.stdout.write('\033[?1000l\033[?1002l\033[?1003l\033[?1006l\033[?1015l')
    sys.stdout.flush()
    
    h, w = stdscr.getmaxyx()
    win_head = curses.newwin(3, w, 0, 0)
    win_chat = curses.newwin(h-6, w-21, 3, 0)
    win_side = curses.newwin(h-6, 20, 3, w-20)
    win_foot = curses.newwin(3, w, h-3, 0)

    inp_buf = ""
    messages = []
    hide_garbage = False
    scroll_offset = 0
    anim_frame = 0
    anim_dots = [".  ", ".. ", "...", " ..", "  ."]

    threading.Thread(target=background_connector, daemon=True).start()

    while running:
        nh, nw = stdscr.getmaxyx()
        if nh != h or nw != w:
            h, w = nh, nw
            win_head.resize(3, w)
            win_chat.resize(h-6, w-21)
            win_side.resize(h-6, 20)
            win_side.mvwin(3, w-20)
            win_foot.resize(3, w)
            win_foot.mvwin(h-3, 0)
            stdscr.clear()

        # --- HEADER ---
        win_head.erase(); win_head.border()
        status = "AES-GCM" if KEY else ("PLAIN" if HAS_CRYPTO else "NO CRYPTO LIB")
        win_head.addstr(1, 2, f"Nick: {NICKNAME} | {status}", curses.color_pair(3))
        
        if connection_state == 0:
            anim_str = f"Connecting {anim_dots[anim_frame % 5]}"
            try: win_head.addstr(1, w - len(anim_str) - 2, anim_str, curses.color_pair(3))
            except: pass
            anim_frame += 1
        elif connection_state == 1:
            conn_str = f"Connected: {ONION[:16]}..."
            try: win_head.addstr(1, w - len(conn_str) - 2, conn_str, curses.color_pair(1))
            except: pass
        else:
            fail_str = "Connection Failed"
            try: win_head.addstr(1, w - len(fail_str) - 2, fail_str, curses.color_pair(4))
            except: pass
        win_head.refresh()
        
        # --- SIDEBAR ---
        win_side.erase(); win_side.border()
        win_side.addstr(0, 2, f" Users ({len(user_list)}) ")
        for idx, u in enumerate(user_list[:h-8]):
            try: win_side.addstr(idx+1, 2, u[:17])
            except: pass
        win_side.refresh()
        
        # --- INPUT ---
        chat_h = h - 8
        try:
            ch = stdscr.getch()
            if ch != -1:
                if ch == curses.KEY_MOUSE:
                    pass  # Eat any mouse events that leak through
                elif ch == curses.KEY_UP:
                    scroll_offset += 1
                elif ch == curses.KEY_DOWN:
                    scroll_offset = max(0, scroll_offset - 1)
                elif ch == curses.KEY_PPAGE:
                    scroll_offset += chat_h
                elif ch == curses.KEY_NPAGE:
                    scroll_offset = max(0, scroll_offset - chat_h)
                elif ch == 12:
                    stdscr.clear(); stdscr.refresh()
                elif ch == 10:
                    if inp_buf:
                        if inp_buf == "/quit": 
                            running = False
                        elif connection_state != 1 and inp_buf != "/quit":
                             messages.append("[LOCAL] Wait for connection...")
                        elif inp_buf == "/help":
                            messages.append("[LOCAL] Commands:")
                            messages.append("  /hide            - Toggle decrypt errors")
                            messages.append("  /changeroom [pw] - Change room key")
                            messages.append("  /changenick [nm] - Change nickname")
                            messages.append("  /quit            - Exit")
                        elif inp_buf == "/hide":
                            hide_garbage = not hide_garbage
                            messages.append(f"[LOCAL] Hide Failed Decrypts: {hide_garbage}")
                        elif inp_buf.startswith("/changeroom "):
                            new_pass = inp_buf.split(" ", 1)[1]
                            KEY = derive_key(new_pass)
                            aesgcm = AESGCM(KEY) if KEY else None
                            messages.append(f"[LOCAL] Changed Room/Key to: {new_pass}")
                        elif inp_buf.startswith("/changenick "):
                            new_n = inp_buf.split(" ",1)[1]
                            sock.sendall(f"__NICK_UPDATE__:{new_n}\n".encode())
                            NICKNAME = new_n
                        elif inp_buf.startswith("/"):
                            messages.append("[LOCAL] Unknown command. Try /help")
                        else:
                            full_msg = f"{NICKNAME}: {inp_buf}"
                            enc_msg = encrypt(full_msg)
                            try: sock.sendall(enc_msg + b"\n")
                            except: messages.append("[LOCAL] Send Failed: Disconnected")
                            messages.append(full_msg)
                        scroll_offset = 0
                        inp_buf = ""
                elif ch == 127 or ch == 263:
                    inp_buf = inp_buf[:-1]
                    scroll_offset = 0
                elif ch >= 32 and ch <= 126:
                    inp_buf += chr(ch)
                    scroll_offset = 0
        except: pass
        
        # --- FOOTER ---
        win_foot.erase(); win_foot.border()
        win_foot.addstr(0, 2, " Type message... ")
        max_inp = w - 6  # account for border + "> " prefix
        if len(inp_buf) > max_inp:
            visible_inp = inp_buf[-(max_inp):]
        else:
            visible_inp = inp_buf
        win_foot.addstr(1, 2, f"> {visible_inp}")
        win_foot.refresh()
        
        # --- INCOMING MESSAGES ---
        try:
            while True:
                tp, content = msg_queue.get_nowait()
                messages.append(content)
        except queue.Empty: pass
        
        # --- RENDER CHAT ---
        win_chat.erase(); win_chat.border()
        chat_w = w - 24
        if chat_w < 4: chat_w = 4
        filtered = [m for m in messages if not (hide_garbage and "[Decryption Failed]" in m)]
        # Wrap all messages into display lines
        wrapped = []
        for m in filtered:
            if len(m) <= chat_w:
                wrapped.append(m)
            else:
                for j in range(0, len(m), chat_w):
                    wrapped.append(m[j:j+chat_w])
        total = len(wrapped)
        max_offset = max(0, total - chat_h)
        if scroll_offset > max_offset: scroll_offset = max_offset
        end = total - scroll_offset
        start = max(0, end - chat_h)
        visible = wrapped[start:end]
        win_chat.addstr(0, 2, " Chat ")
        for i, ln in enumerate(visible):
            try: win_chat.addstr(i+1, 1, ln)
            except: pass
        win_chat.refresh()
        time.sleep(0.05)


def main():
    try: curses.wrapper(tui)
    except KeyboardInterrupt: pass

if __name__ == "__main__": main()
_PYTHON_EOF_
}

# --- Main Menu ---
check_deps
write_server
write_client

while true; do
    clear
    echo -e "${GREEN}=== Torch ===${NC}"
    echo "1. Host New Room"
    echo "2. Join Existing Room"
    echo "3. Show Onion Address"
    echo "4. Stop Hosting (Kill Processes)"
    echo "5. Rotate Onion Address"
    echo "6. Uninstall (Wipe Data)"
    echo "7. Exit"
    read -p "> " CHOICE

    case "$CHOICE" in
        1)
            if ! start_tor; then
                echo -e "${RED}[!] Failed to start Tor. Cannot host.${NC}"
                read -p "Press Enter to continue..."
                continue
            fi
            if [ ! -f "$HS_DIR/hostname" ]; then
                echo -e "${BLUE}[*] Waiting for Onion Address...${NC}"
                for _w in {1..30}; do
                    [ -f "$HS_DIR/hostname" ] && break
                    sleep 1
                done
            fi
            if [ ! -f "$HS_DIR/hostname" ]; then
                echo -e "${RED}[!] Onion address not generated. Check Tor logs.${NC}"
                read -p "Press Enter to continue..."
                continue
            fi
            ONION=$(cat "$HS_DIR/hostname")
            ONION_DISPLAY="${ONION%.onion}"
            echo -e "${GREEN}=== Hosting ===${NC}"
            echo -e "Onion: ${BLUE}$ONION_DISPLAY${NC}"
            echo "Share this with your friend."
            read -p "Room Password (- for none): " PASS
            read -p "Nickname: " NICK
            echo -e "${BLUE}[*] Starting Server...${NC}"
            python3 "$PY_SERVER" "$SERVER_PORT" > /dev/null 2>&1 &
            echo $! > "$PIDS_DIR/server.pid"
            python3 "$PY_CLIENT" "$ONION" "$PASS" "$NICK"
            ;;
        2)
            if ! start_tor; then
                echo -e "${RED}[!] Failed to start Tor. Cannot join.${NC}"
                read -p "Press Enter to continue..."
                continue
            fi
            echo -e "${GREEN}=== Joining ===${NC}"
            read -p "Onion Address: " ONION
            # Auto-append .onion if not provided
            [[ "$ONION" != *.onion ]] && ONION="${ONION}.onion"
            read -p "Room Password: " PASS
            read -p "Nickname: " NICK
            python3 "$PY_CLIENT" "$ONION" "$PASS" "$NICK"
            ;;
        3)
            if [ -f "$HS_DIR/hostname" ]; then
                ONION_DISPLAY=$(cat "$HS_DIR/hostname")
                ONION_DISPLAY="${ONION_DISPLAY%.onion}"
                echo -e "${GREEN}Current Onion Address:${NC}"
                echo "$ONION_DISPLAY"
            else
                echo -e "${RED}[!] No Onion address found. You must Host first.${NC}"
            fi
            read -p "Press Enter..."
            ;;
        4)
            stop_all
            read -p "Press Enter to continue..."
            ;;
        5)
            echo -e "${YELLOW}[!] This will generate a new .onion address.${NC}"
            echo -e "${YELLOW}    Anyone using your old address will no longer be able to connect.${NC}"
            read -p "Are you sure? (y/n): " CONFIRM
            if [ "$CONFIRM" == "y" ]; then
                stop_all
                echo -e "${BLUE}[*] Wiping hidden service identity...${NC}"
                rm -rf "$HS_DIR"
                mkdir -p -m 700 "$HS_DIR"
                echo -e "${BLUE}[*] Restarting Tor to generate new address...${NC}"
                if start_tor; then
                    for _w in {1..30}; do
                        [ -f "$HS_DIR/hostname" ] && break
                        sleep 1
                    done
                    if [ -f "$HS_DIR/hostname" ]; then
                        ONION_DISPLAY=$(cat "$HS_DIR/hostname")
                        ONION_DISPLAY="${ONION_DISPLAY%.onion}"
                        echo -e "${GREEN}[+] New Onion Address:${NC}"
                        echo "$ONION_DISPLAY"
                    else
                        echo -e "${RED}[!] New address not generated yet. Try 'Show Onion Address' later.${NC}"
                    fi
                else
                    echo -e "${RED}[!] Failed to restart Tor.${NC}"
                fi
            else
                echo "Aborted."
            fi
            read -p "Press Enter to continue..."
            ;;
        6)
            uninstall
            ;;
        7)
            exit 0
            ;;
        *)
            echo "Invalid option."
            sleep 1
            ;;
    esac
done
