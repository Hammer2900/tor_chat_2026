# Torch

[Demo Install](https://streamable.com/lv53wq)

![Example Room](https://gitlab.com/here_forawhile/torch/-/blob/119acb3fa5c750601c0dd44958aad10e28d46642/Example_Room.jpeg)

A peer-to-peer encrypted chat application that routes all traffic through the Tor network using hidden services. Operates entirely from a single shell script with no external servers, no accounts, and no chat logs written to disk.

---

## Overview

Torch allows two or more users to communicate over the Tor network with end-to-end AES-256-GCM encryption. One user hosts a chat room, which generates a `.onion` address. Other users connect to that address through Tor. All message content is held exclusively in memory and is permanently lost when the application closes.

The application consists of three components, all generated and managed by a single `torch.sh` shell script:

- **Tor Hidden Service** — Provides a `.onion` address so the host is reachable without exposing their IP address.
- **Python Chat Server** — A lightweight TCP relay that accepts connections, broadcasts messages, and tracks connected users.
- **Python Chat Client** — A curses-based terminal UI that handles encryption, decryption, and message display.

---

## Requirements

- **Operating System**: Any Linux distribution (Debian, Arch, Fedora, openSUSE, RHEL/CentOS) or Termux on Android.
- **Dependencies**: `tor`, `python3`, `sox`, `lsof`, and the Python `cryptography` library.

The script will detect missing dependencies and attempt to install them automatically using the system's package manager (`apt`, `pacman`, `dnf`, `zypper`, `yum`, or Termux `pkg`).

---

## Usage

```
chmod +x torch.sh
./torch.sh
```

### Main Menu

| Option | Description |
|--------|-------------|
| 1. Host New Room | Starts Tor, generates a `.onion` address, launches the server and client. |
| 2. Join Existing Room | Connects to a remote `.onion` address through Tor. |
| 3. Show Onion Address | Displays the current `.onion` address if one has been generated. |
| 4. Stop Hosting | Terminates the server, client, and Tor processes. |
| 5. Rotate Onion Address | Destroys the current hidden service identity and generates a new `.onion` address. |
| 6. Uninstall | Stops all processes and deletes all application data. |
| 7. Exit | Exits the script. |

### Hosting a Room

1. Select option 1 from the main menu.
2. The script starts a private Tor instance and waits for circuit establishment.
3. Once connected, the generated `.onion` address is displayed. Share this address with anyone who should join.
4. Enter a room password (or `-` for no encryption) and a nickname.
5. The chat client launches.

### Joining a Room

1. Select option 2 from the main menu.
2. The script starts a private Tor instance.
3. Enter the `.onion` address provided by the host, the room password, and a nickname.
4. The client connects through Tor's SOCKS5 proxy and enters the chat.

### Chat Commands

| Command | Description |
|---------|-------------|
| `/help` | Display available commands. |
| `/hide` | Toggle display of failed decryption messages. |
| `/changeroom [password]` | Switch to a different encryption key without reconnecting. |
| `/changenick [name]` | Change your display nickname. |
| `/quit` | Exit the chat client. |

### Keyboard Controls

| Key | Action |
|-----|--------|
| Arrow Up / Down | Scroll through chat history. |
| Page Up / Page Down | Scroll by one full page. |
| Enter | Send the current message. |
| Ctrl+L | Refresh the screen. |

---

## Encryption

When a room password is provided, all messages are encrypted using **AES-256-GCM** (Galois/Counter Mode). The encryption key is derived from the password using **PBKDF2-HMAC-SHA256** with 100,000 iterations and a fixed salt. Each message uses a unique 12-byte random nonce.

Messages are transmitted in the format `ENC:<nonce_hex>:<ciphertext_hex>`. The server relays these encrypted payloads without the ability to decrypt them.

If no password is set (using `-`), messages are sent in plaintext.

Users in the same room must use the same password. Messages encrypted with a different key will display as `[Decryption Failed]`, which can be hidden with the `/hide` command. This allows multiple isolated "rooms" to exist on the same server simultaneously.

---

## Architecture

### Network Flow

```
[Client A] --AES-GCM--> [Tor SOCKS5] ---> [Tor Network] ---> [Hidden Service] ---> [Server] ---> [Tor Network] ---> [Client B]
```

### Server (`server.py`)

- Binds to `127.0.0.1:9001` and accepts TCP connections.
- Maintains an in-memory list of connected clients and their nicknames.
- Broadcasts incoming messages to all other connected clients.
- Retains the last 100 encrypted messages in a `collections.deque` so new joiners receive recent history.
- Broadcasts a user list update (`__USERS__:nick1,nick2,...`) whenever someone joins or leaves.

### Client (`client.py`)

- Connects to the server through Tor's SOCKS5 proxy (127.0.0.1:9050) using the SOCKS5 protocol directly (no external SOCKS library required).
- Displays a curses-based terminal UI with four panels:
  - **Header** — Shows nickname, encryption status, and connection state.
  - **Chat** — Scrollable message display area.
  - **Sidebar** — Lists currently connected users.
  - **Input** — Text entry area for composing messages.
- Encrypts outgoing messages and decrypts incoming messages locally.
- Retries connection up to 20 times (with 3-second intervals) if the initial connection fails.

### Tor Instance

- Runs a private Tor daemon with its own `torrc`, data directory, and PID file.
- Configured to expose the chat server as a Tor hidden service (v3 onion).
- Uses `RunAsDaemon 1` so it forks into the background.
- Cookie authentication is enabled on the control port (9051).

---

## Data Storage

All files are stored in the same directory as the script. No data is written outside of this directory.

| Path | Purpose |
|------|---------|
| `tor_data/` | Tor daemon state and cached consensus data. |
| `hidden_service/` | Onion address private keys and hostname file. |
| `logs/tor.log` | Tor daemon bootstrap and status output. |
| `pids/` | PID files for process management. |
| `server.py` | Auto-generated server source code. |
| `client.py` | Auto-generated client source code. |
| `torrc` | Auto-generated Tor configuration file. |

**No chat messages are ever written to disk.** All message content exists exclusively in process memory and is lost when the application terminates.

---

## Security Considerations

- All traffic is routed through Tor. Neither the host nor the client exposes their IP address to each other or to any observer.
- The server cannot read encrypted messages. It operates as a relay for opaque ciphertext.
- The encryption key never leaves the client. It is derived locally from the room password.
- The PBKDF2 key derivation uses a fixed salt. Users who set the same password will derive the same key. This is by design to allow multiple clients to share a room without a key exchange protocol.
- The hidden service private key (stored in `hidden_service/`) controls your `.onion` address. Protect this directory. Use "Rotate Onion Address" if you believe it has been compromised.
- Mouse input is disabled in the terminal to prevent interaction artifacts.

---

## Uninstallation

Select option 6 from the main menu or manually delete the application directory. All data, keys, and generated files are contained within that single directory.

---

## License

This project is licensed under the [MIT License](LICENSE).
