# ZeroTier Jumpbox

A Docker container that acts as a bridge to a ZeroTier network. Deploy it on any Docker host (cloud VM, NAS, Raspberry Pi, etc.) to grant devices without ZeroTier access to your ZeroTier network via SSH tunnelling.

## Use Cases

### 1. Laptop/Device Without ZeroTier

Connect from a machine that cannot run ZeroTier (corporate laptop, restricted device, etc.):

```
Laptop (no ZT) --SSH--> Jumpbox (has ZT) --SSH--> ZeroTier hosts
```

### 2. Cloud-Deployed Bridge

Run the jumpbox on a public cloud VM to access your ZeroTier network from anywhere:

```
Internet --SSH--> Cloud VM (jumpbox) --ZT--> Private ZeroTier network
```

### 3. Shared Access Point

A single point of entry to the ZeroTier network for a team:

```
User A --SSH-->
User B --SSH--> Jumpbox --ZT--> ZeroTier network
User C --SSH-->
```

## Architecture

```
+------------------------------------------+
|              Docker Host                  |
|  +------------------------------------+  |
|  |        zerotier-jumpbox           |  |
|  |  +----------------+  +----------+  |  |
|  |  |  ZeroTier One  |  |  sshd    |  |  |
|  |  |  (zerotier-one)|  | (port 22)|  |  |
|  |  +--------+-------+  +-----+----+  |  |
|  |           |                  |      |  |
|  |  +--------v-------+         |      |  |
|  |  | zerotier-cli   |         |      |  |
|  |  +----------------+         |      |  |
|  +-----------------------------+------+  |
|  network_mode: host                      |
|  /dev/net/tun device                     |
|  ./ssh mounted to /root/.ssh             |
+------------------------------------------+
```

### Key Components

- **ZeroTier One** -- Creates a secure virtual network interface, connecting the container to your ZeroTier network
- **zerotier-cli** -- Command-line tool for managing the ZeroTier connection (join, status, listnetworks, etc.)
- **sshd** -- OpenSSH server allowing inbound SSH to the container via its ZeroTier IP
- **Host networking** -- Container shares the host's network stack, required for TUN/TAP device

### Volume Mounts

| Host Path | Container Path | Purpose |
|-----------|---------------|---------|
| `zerotier-data` (named volume) | `/var/lib/zerotier-one` | Persists ZeroTier identity across restarts |
| `./ssh` | `/root/.ssh` | SSH keys for inbound and outbound auth |

## Prerequisites

- Docker with Compose v2
- A ZeroTier network (create one at [my.zerotier.com](https://my.zerotier.com))

## Quick Start

1. Clone this repository:

```bash
git clone <repo-url>
cd zerotier-jumpbox
```

2. Set your ZeroTier network ID in `docker-compose.yml` (line 10) AND in `Dockerfile` (line 4):

```yaml
# docker-compose.yml
environment:
  - ZT_NETWORK=<your-network-id>
```

```dockerfile
# Dockerfile
ENV ZT_NETWORK=<your-network-id>
```

3. Build and start the container:

```bash
docker compose build --no-cache
docker compose up -d
```

4. Check the container is running and joined the network:

```bash
docker logs zerotier-jumpbox
docker exec zerotier-jumpbox zerotier-cli status
```

5. Authorize the node in your [ZeroTier Central](https://my.zerotier.com) dashboard. Find the node by its 10-character ID shown in the status output.

6. Set up SSH keys (see below).

## SSH Key Setup

Create a `./ssh` directory in the project root with the following files.

### For Inbound Access (SSH into the jumpbox)

Place the public keys of people who should be able to SSH into the container:

```bash
mkdir -p ./ssh
cp ~/.ssh/id_rsa.pub ./ssh/authorized_keys
```

Multiple keys? Append them:

```bash
cat ~/.ssh/id_rsa.pub >> ./ssh/authorized_keys
cat ~/other_key.pub >> ./ssh/authorized_keys
```

These are mounted to `/root/.ssh/authorized_keys` inside the container, allowing public-key authentication for user `root`.

### For Outbound Access (SSH from jumpbox to other ZeroTier hosts)

Place a private key that the jumpbox will use to connect to other nodes on the ZeroTier network:

```bash
cp ~/.ssh/id_rsa ./ssh/id_rsa
```

Ensure correct permissions:

```bash
icacls ./ssh\id_rsa /inheritance:r /grant:r "$($env:USERNAME):(R)"  # Windows
# or on Linux:
chmod 600 ./ssh/id_rsa
```

Now from inside the jumpbox you can SSH to any host on the ZeroTier network:

```bash
docker exec -it zerotier-jumpbox /bin/bash
ssh phil@172.28.77.70
```

### Generate a Dedicated Key for the Jumpbox

```bash
ssh-keygen -t rsa -b 4096 -f ./ssh/id_rsa -N ""
```

Then add `./ssh/id_rsa.pub` to the `~/.ssh/authorized_keys` on each ZeroTier host you want to reach.

## Security

**Do not commit sensitive files to your fork of this repository.**

The following must never end up in git:

| What | Why |
|------|-----|
| `ssh/` directory | Contains private keys, `authorized_keys`, and `known_hosts` |
| `.env` files | Could contain your ZeroTier network ID or other secrets |
| `zerotier-data/` (Docker volume) | Contains the ZeroTier node's secret identity key -- if leaked, someone can impersonate your node |

The included `.gitignore` blocks these automatically. Verify with `git status` before committing:

```bash
git status
# Confirm ssh/, .env, and zerotier-data/ are NOT listed
```

If you accidentally commit a secret, assume it is compromised. Revoke the key in ZeroTier Central and rotate all SSH keys immediately.

## Use

### Inbound -- SSH into the jumpbox

Once `authorized_keys` is mounted, connect from any machine on the ZeroTier network:

```bash
ssh root@<jumpbox-zerotier-ip>
```

### Outbound -- SSH through the jumpbox (ProxyJump)

Use the jumpbox as an SSH gateway to reach other ZeroTier hosts:

```bash
ssh -J root@<jumpbox-zt-ip> phil@<target-zt-ip>
```

Or with a `~/.ssh/config` entry:

```
Host zerotier-jumpbox
  HostName <jumpbox-zt-ip>
  User root

Host *.zt
  ProxyJump zerotier-jumpbox
  User phil
```

Then simply:

```bash
ssh server1.zt
```

### Container Shell

```bash
docker exec -it zerotier-jumpbox /bin/bash
```

## Managing ZeroTier

All standard `zerotier-cli` commands work inside the container:

```bash
docker exec zerotier-jumpbox zerotier-cli status
docker exec zerotier-jumpbox zerotier-cli listnetworks
docker exec zerotier-jumpbox zerotier-cli info
docker exec zerotier-jumpbox zerotier-cli join <network-id>
docker exec zerotier-jumpbox zerotier-cli leave <network-id>
```

## Host Resolution

Add hostname-to-IP mappings so you can SSH by name instead of IP:

```yaml
services:
  zerotier:
    ...
    extra_hosts:
      - "server1:172.28.77.70"
      - "server2:172.28.77.71"
```

Then:

```bash
docker exec zerotier-jumpbox ssh phil@server1
```

Alternatively, configure a DNS server on your ZeroTier network for automatic resolution.

## Configuration Reference

### Files to Edit

| File | Line | What to Change |
|------|------|----------------|
| `docker-compose.yml` | 10 | Replace `<your-network-id>` |
| `Dockerfile` | 4 | Replace `<your-network-id>` |
| `docker-compose.yml` | `extra_hosts` | Hostname-to-IP mappings for your ZeroTier hosts |

### Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `ZT_NETWORK` | (none) | ZeroTier network ID to join on startup |

### Docker Compose Reference

| Setting | Value | Purpose |
|---------|-------|---------|
| `network_mode` | `host` | Required for TUN/TAP device access |
| `cap_add` | `NET_ADMIN` | Required for network interface configuration |
| `devices` | `/dev/net/tun` | TUN/TAP device for virtual network interface |
| `extra_hosts` | (none) | Static hostname-to-IP mappings in `/etc/hosts` |

## Building

After making changes, rebuild:

```bash
docker compose build --no-cache
docker compose up -d
```
