# DEV_DOC — Inception Project Developer Documentation

This document explains how a developer can set up the Inception environment from scratch, build and launch the project, manage containers and volumes using Docker and Makefile commands, and understand how data persistence works.

---

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [Repository Structure](#repository-structure)
3. [Environment Setup from Scratch](#environment-setup-from-scratch)
4. [Building and Launching the Project](#building-and-launching-the-project)
5. [Makefile Reference](#makefile-reference)
6. [Docker Compose Commands](#docker-compose-commands)
7. [Managing Individual Containers](#managing-individual-containers)
8. [Volume Management and Data Persistence](#volume-management-and-data-persistence)
9. [Network Inspection](#network-inspection)
10. [Port Architecture — Port 443 Only](#port-architecture--port-443-only)
11. [Service-by-Service Technical Details](#service-by-service-technical-details)
12. [Configuration Modification (Evaluation Scenario)](#configuration-modification-evaluation-scenario)
13. [Secrets and Security](#secrets-and-security)
14. [Debugging Guide](#debugging-guide)

---

## Prerequisites

The following must be installed on the virtual machine before proceeding:

```bash
# Docker Engine (includes Docker Compose as a plugin)
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER  # Add current user to docker group
newgrp docker                  # Apply group change without logout

# Verify installation
docker --version               # Docker version 24.x or later
docker compose version         # Docker Compose version 2.x or later

# Other required tools
sudo apt-get install -y make openssl
```

**Minimum system requirements:**
- OS: Debian Bullseye / Ubuntu 22.04 LTS or later
- RAM: 4 GB (8 GB recommended)
- Disk: 20 GB free space
- CPU: 2 cores minimum

---

## Repository Structure

```
Inception/                              ← Repository root
│
├── Makefile                            ← All management commands
│
├── secrets/                            ← Sensitive files — GITIGNORED, never commit
│   ├── credentials.txt                 ← WordPress admin password + FTP password
│   ├── db_password.txt                 ← MariaDB application user password
│   └── db_root_password.txt            ← MariaDB root password
│
└── srcs/                               ← All Docker configuration
    ├── .env                            ← Non-sensitive env vars — GITIGNORED
    ├── docker-compose.yml              ← Full stack definition
    └── requirements/
        ├── nginx/
        │   ├── Dockerfile              ← Builds NGINX image with TLS cert
        │   └── conf/
        │       └── nginx.conf          ← Single server block on port 443 only
        ├── wordpress/
        │   ├── Dockerfile              ← Builds WordPress + PHP-FPM image
        │   └── tools/
        │       └── wp-setup.sh         ← WP install + Redis setup script
        ├── mariadb/
        │   ├── Dockerfile              ← Builds MariaDB image
        │   └── tools/
        │       └── init-db.sh          ← DB init + user creation script
        └── bonus/
            ├── redis/
            │   └── Dockerfile
            ├── ftp/
            │   ├── Dockerfile
            │   └── tools/
            │       └── ftp-setup.sh    ← vsftpd config + user creation
            ├── static-site/
            │   ├── Dockerfile
            │   └── www/
            │       └── index.html      ← Static HTML page
            ├── adminer/
            │   └── Dockerfile
            └── portainer/
                └── Dockerfile
```

---

## Environment Setup from Scratch

Follow these steps in order on a fresh virtual machine.

### Step 1 — Install Docker

```bash
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER
newgrp docker
```

### Step 2 — Clone the repository

```bash
git clone <repository-url> Inception
cd Inception
```

### Step 3 — Create the secrets directory and files

These files must be created manually and are never in the repository.

```bash
mkdir -p secrets

# MariaDB application user password (used by WordPress and Adminer)
echo "WpDbPass42!" > secrets/db_password.txt

# MariaDB root password (used only during DB initialisation)
echo "RootDbPass42!" > secrets/db_root_password.txt

# WordPress admin password + FTP user password (same secret, two consumers)
echo "WpAdmin42!" > secrets/credentials.txt
```

**Password requirements:** Choose strong passwords. They must not contain characters that could break shell commands (avoid single quotes `'` and backslashes `\` in passwords used in shell heredocs).

### Step 4 — Create the `.env` file

```bash
cat > srcs/.env << 'EOF'
DOMAIN_NAME=jiezhang.42.fr
MYSQL_DATABASE=wordpress
MYSQL_USER=wpuser
WP_TITLE=Inception by jiezhang
WP_ADMIN_USER=jiezhang
WP_ADMIN_EMAIL=jiezhang@student.42.fr
WP_USER=editor42
WP_USER_EMAIL=editor@student.42.fr
FTP_USER=ftpuser
FTP_PASV_ADDRESS=127.0.0.1
EOF
```

**Important constraints from the subject:**
- `WP_ADMIN_USER` must NOT contain `admin`, `Admin`, `administrator`, or `Administrator`
- `DOMAIN_NAME` must be `<login>.42.fr` (replace `jiezhang` with your login)
- `FTP_PASV_ADDRESS` must be the VM's actual IP if FTP is accessed from outside the VM

### Step 5 — Configure the domain name

```bash
make setup-hosts
# Equivalent to: echo "127.0.0.1 jiezhang.42.fr" >> /etc/hosts
```

Verify:
```bash
grep jiezhang /etc/hosts
# Expected: 127.0.0.1 jiezhang.42.fr
```

### Step 6 — Verify the `.gitignore`

Ensure the following are ignored (never committed):

```gitignore
secrets/
srcs/.env
```

Verify no secrets are tracked:
```bash
git status  # Should NOT show secrets/ or srcs/.env
```

---

## Building and Launching the Project

### First build and start

```bash
make
```

This runs `make create-dirs` (creates host data directories) then `docker compose up --build -d`.

**What happens during first run:**

1. Docker builds all 8 images from their Dockerfiles
2. Docker Compose creates the `inception-network` bridge network
3. Docker Compose creates the named volumes (`wordpress`, `mariadb`, `static`, `portainer_data`)
4. Containers start in dependency order:
   - `mariadb` starts first; Docker Compose waits for its healthcheck to pass
   - `redis` starts in parallel with `mariadb`
   - `wordpress` starts after `mariadb` (healthy) and `redis` (started)
   - `nginx`, `ftp`, `adminer`, `static-site`, `portainer` start after `wordpress`
5. `init-db.sh` initialises the MariaDB database (creates database, user, sets passwords)
6. `wp-setup.sh` downloads WordPress, installs it, creates users, installs Redis plugin
7. `ftp-setup.sh` creates the FTP user and configures vsftpd

**First-run duration:** Approximately 1-3 minutes depending on network speed (WP-CLI downloads WordPress core).

### Verifying the build succeeded

```bash
make ps
```

All 8 containers should show `Up`. MariaDB should show `Up (healthy)`.

```bash
# Test HTTPS access
curl -k -I https://jiezhang.42.fr/
# Expected: HTTP/2 200

# Verify only port 443 is exposed for web traffic
docker ps --format "table {{.Names}}\t{{.Ports}}"
# nginx: 0.0.0.0:443->443/tcp
# ftp:   0.0.0.0:21->21/tcp, 0.0.0.0:21100-21110->21100-21110/tcp
# (all others: internal ports only)
```

---

## Makefile Reference

| Target | Command | Description |
|---|---|---|
| `all` (default) | `make` | Create dirs + build images + start containers |
| `create-dirs` | `make create-dirs` | Create `/home/jiezhang/data/{wordpress,mariadb,static}` |
| `stop` | `make stop` | Stop all containers (data preserved) |
| `start` | `make start` | Restart stopped containers |
| `down` | `make down` | Remove containers + network (data preserved) |
| `re` | `make re` | `down` + `all` (full rebuild, data preserved) |
| `clean` | `make clean` | Remove containers + images + volumes |
| `fclean` | `make fclean` | `clean` + delete `/home/jiezhang/data/` (destroys all data) |
| `rebuild` | `make rebuild` | `fclean` + `all` (total fresh start) |
| `ps` | `make ps` | Show container status |
| `logs` | `make logs` | Tail all logs |
| `logs s=<n>` | `make logs s=nginx` | Tail logs for specific service |
| `setup-hosts` | `make setup-hosts` | Add `jiezhang.42.fr` to `/etc/hosts` |

**When to use which target:**

- **Normal development iteration:** `make re` (rebuilds without losing data)
- **Changed a Dockerfile:** `make re` (rebuilds the image)
- **Changed `docker-compose.yml`:** `make down && make` (applies compose changes)
- **Changed passwords in secrets:** `make fclean && make` (full reset needed)
- **Evaluation fresh start:** `make rebuild`

---

## Docker Compose Commands

The Compose file is at `srcs/docker-compose.yml`. All `docker compose` commands must specify it:

```bash
docker compose -f srcs/docker-compose.yml <command>
```

Or use the Makefile which wraps this automatically.

### Useful Docker Compose commands

```bash
# Build or rebuild all images (without starting)
docker compose -f srcs/docker-compose.yml build

# Build or rebuild a specific service image
docker compose -f srcs/docker-compose.yml build nginx

# Start all services (containers must be built already)
docker compose -f srcs/docker-compose.yml up -d

# Build and start everything in one command
docker compose -f srcs/docker-compose.yml up --build -d

# Rebuild only one service without stopping others
docker compose -f srcs/docker-compose.yml build nginx
docker compose -f srcs/docker-compose.yml up -d --no-deps nginx

# Stop and remove containers + network (volumes preserved)
docker compose -f srcs/docker-compose.yml down

# Stop and remove containers + network + volumes
docker compose -f srcs/docker-compose.yml down -v

# Stop and remove containers + network + images + volumes
docker compose -f srcs/docker-compose.yml down --rmi all -v

# View running services
docker compose -f srcs/docker-compose.yml ps

# Follow logs for all services
docker compose -f srcs/docker-compose.yml logs -f

# Follow logs for a specific service
docker compose -f srcs/docker-compose.yml logs -f wordpress

# Execute a command inside a running container
docker compose -f srcs/docker-compose.yml exec wordpress bash
```

---

## Managing Individual Containers

```bash
# List all running containers
docker ps

# List all containers (including stopped)
docker ps -a

# Start a specific stopped container
docker start wordpress

# Stop a specific container gracefully
docker stop nginx

# Force kill a non-responding container
docker kill nginx

# Restart a container
docker restart wordpress

# Remove a stopped container
docker rm wordpress

# Open an interactive shell inside a running container
docker exec -it wordpress bash
docker exec -it mariadb bash
docker exec -it nginx bash

# View logs for a specific container (last 50 lines, then follow)
docker logs --tail=50 -f wordpress

# Inspect a container's full configuration (IP, mounts, env vars, etc.)
docker inspect wordpress
docker inspect mariadb | grep -A 10 '"Health"'

# View container resource usage (CPU, memory, network)
docker stats
```

---

## Volume Management and Data Persistence

### How data persists in this project

This project uses **named volumes with bind device** configuration. The named volumes are defined in `docker-compose.yml`:

```yaml
volumes:
  wordpress:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/jiezhang/data/wordpress

  mariadb:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/jiezhang/data/mariadb

  static:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/jiezhang/data/static

  portainer_data:
    driver: local
```

**What this means:**
- The host directory `/home/jiezhang/data/wordpress` is mounted inside the `wordpress`, `nginx`, and `ftp` containers at `/var/www/html`
- The host directory `/home/jiezhang/data/mariadb` is mounted inside `mariadb` at `/var/lib/mysql`
- When containers are removed, the data on the host survives
- Volumes are managed by Docker (`docker volume ls` shows them, `docker volume inspect` shows their details)

### Volume commands

```bash
# List all Docker volumes
docker volume ls

# Inspect a specific volume (shows host path, driver, options)
docker volume inspect inception_wordpress
docker volume inspect inception_mariadb
docker volume inspect inception_static

# Expected output for docker volume inspect inception_wordpress:
# "Options": {
#     "device": "/home/jiezhang/data/wordpress",
#     "o": "bind",
#     "type": "none"
# }

# Verify data exists on the host
ls /home/jiezhang/data/wordpress     # Should show WordPress files after first run
ls /home/jiezhang/data/mariadb       # Should show MySQL data directory files

# Remove a specific volume (container must be stopped first)
docker volume rm inception_wordpress

# Remove all volumes used by the Compose project
docker compose -f srcs/docker-compose.yml down -v
```

### Data persistence test (evaluation scenario)

1. Visit `https://jiezhang.42.fr/` and create a WordPress post
2. Run `make stop` to stop all containers
3. Run `make start` to restart
4. Verify the post still exists — this proves data persists across container restarts

For the harder persistence test:
1. Create a WordPress post
2. Run `make down` (removes containers)
3. Run `make` (rebuilds and restarts)
4. Verify the post still exists — this proves data persists even across container removal

---

## Network Inspection

```bash
# List all Docker networks
docker network ls

# Inspect the Inception network
docker network inspect inception_inception-network
# Shows: all containers, their IPs, subnet, driver (bridge)

# Verify inter-container DNS resolution by service name
docker exec -it wordpress bash -c "apt-get update -qq && apt-get install -y netcat -qq && nc -zv mariadb 3306"
docker exec -it wordpress bash -c "nc -zv redis 6379"
docker exec -it nginx bash -c "apt-get update -qq && apt-get install -y netcat -qq && nc -zv wordpress 9000"
docker exec -it nginx bash -c "nc -zv adminer 8080"
docker exec -it nginx bash -c "nc -zv portainer 9443"

# Verify only port 443 is exposed for web traffic
docker ps --format "table {{.Names}}\t{{.Ports}}"
# nginx: 0.0.0.0:443->443/tcp
# ftp:   0.0.0.0:21->21/tcp, 0.0.0.0:21100-21110->21100-21110/tcp
# all others: internal ports only (no 0.0.0.0: prefix)

# Verify that HTTP (port 80) is NOT accessible
curl http://jiezhang.42.fr         # Should fail or be refused

# Verify HTTPS works via port 443
curl -vk https://jiezhang.42.fr/   # Should return HTTP/2 200

# Verify all services accessible through port 443
curl -vk https://jiezhang.42.fr/adminer/
curl -vk https://jiezhang.42.fr/static/
curl -vk https://jiezhang.42.fr/portainer/

# Verify TLS version
openssl s_client -connect jiezhang.42.fr:443 -tls1_3 2>&1 | grep "Protocol"
# Expected: Protocol: TLSv1.3
```

---

## Port Architecture — Port 443 Only

### The requirement

The subject states: *"Your NGINX container must be the only entrypoint into your infrastructure via the port 443 only."*

### Implementation: URL path-based routing

All web services are routed through a **single NGINX server block on port 443** using URL path routing:

```
https://jiezhang.42.fr/             → WordPress   (FastCGI to wordpress:9000)
https://jiezhang.42.fr/adminer/     → Adminer     (proxy_pass to adminer:8080)
https://jiezhang.42.fr/static/      → Static Site  (alias /var/www/static/)
https://jiezhang.42.fr/portainer/   → Portainer   (proxy_pass to portainer:9443)
```

### nginx.conf location blocks

```nginx
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name jiezhang.42.fr;

    ssl_certificate     /etc/ssl/certs/nginx-selfsigned.crt;
    ssl_certificate_key /etc/ssl/private/nginx-selfsigned.key;
    ssl_protocols       TLSv1.2 TLSv1.3;
    ssl_ciphers         HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers on;

    # WordPress at /
    root /var/www/html;
    index index.php index.html;

    location / {
        try_files $uri $uri/ /index.php?$args;
    }

    location ~ \.php$ {
        include         fastcgi_params;
        fastcgi_pass    wordpress:9000;
        fastcgi_index   index.php;
        fastcgi_param   SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_param   PATH_INFO $fastcgi_path_info;
    }

    location ~ /\. {
        deny all;
        return 404;
    }

    # Adminer at /adminer/
    location /adminer/ {
        proxy_pass          http://adminer:8080/;
        proxy_set_header    Host              $host;
        proxy_set_header    X-Real-IP         $remote_addr;
        proxy_set_header    X-Forwarded-For   $proxy_add_x_forwarded_for;
        proxy_set_header    X-Forwarded-Proto $scheme;
        proxy_redirect      http://adminer:8080/ /adminer/;
    }

    # Static site at /static/
    location /static/ {
        alias /var/www/static/;
        index index.html;
        try_files $uri $uri/ =404;
    }

    # Portainer at /portainer/ — WebSocket-enabled
    location /portainer/ {
        proxy_pass          https://portainer:9443/;
        proxy_set_header    Host              $host;
        proxy_set_header    X-Real-IP         $remote_addr;
        proxy_set_header    X-Forwarded-For   $proxy_add_x_forwarded_for;
        proxy_set_header    X-Forwarded-Proto $scheme;
        proxy_http_version  1.1;
        proxy_set_header    Upgrade    $http_upgrade;
        proxy_set_header    Connection "upgrade";
        proxy_ssl_verify    off;
        proxy_read_timeout  90s;
    }
}
```

### Why FTP retains its ports

FTP is a binary protocol that cannot be tunnelled through HTTPS. The subject explicitly allows bonus services to open additional ports: *"you may open more ports to suit your needs."* FTP is a bonus service — ports 21 and 21100-21110 are a justified and explicitly permitted exception.

---

## Service-by-Service Technical Details

### NGINX

**Build argument:**
```yaml
build:
  context: ./requirements/nginx
  args:
    BUILD_LOGIN: jiezhang
```

**SSL certificate generation** (inside the Dockerfile):
```dockerfile
RUN openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/ssl/private/nginx-selfsigned.key \
    -out /etc/ssl/certs/nginx-selfsigned.crt \
    -subj "/CN=${BUILD_LOGIN}.42.fr"
```

**Shared volumes:**
- `wordpress` volume mounted at `/var/www/html` — shared with `wordpress` and `ftp` containers
- `static` volume mounted at `/var/www/static` — shared with `static-site` container

**Portainer WebSocket note:** Portainer requires WebSocket for live console and log streaming. The `Upgrade` and `Connection` headers in the `/portainer/` location block enable this. `proxy_ssl_verify off` is needed because Portainer uses its own self-signed certificate internally.

---

### WordPress

**Entrypoint:** `wp-setup.sh` — runs as PID 1 via `ENTRYPOINT ["/wp-setup.sh"]`

**Key design decisions:**
- First-run guard: checks for `wp-config.php` to avoid re-installing on restart
- Uses WP-CLI (`wp`) for all WordPress management commands
- Secrets are read from `/run/secrets/` files, not environment variables
- `exec php-fpm7.4 -F -R` at the end: replaces the shell with PHP-FPM as PID 1

**PHP-FPM listens on port 9000.** NGINX connects to `wordpress:9000` via FastCGI.

**Redis integration:**
```bash
wp plugin install redis-cache --activate --path="${WP_PATH}" --allow-root
wp config set WP_REDIS_HOST redis --path="${WP_PATH}" --allow-root
wp config set WP_REDIS_PORT 6379 --raw --path="${WP_PATH}" --allow-root
wp redis enable --path="${WP_PATH}" --allow-root
```

---

### MariaDB

**Entrypoint:** `init-db.sh` — runs as PID 1

**Key design decisions:**
- Uses `mysql_install_db` for a clean first-time initialisation
- Starts a temporary instance with `--skip-networking` for safe configuration
- Polling loop waits for the socket before running SQL
- `exec mysqld --user=mysql --bind-address=0.0.0.0` at the end: binds to all interfaces so WordPress can connect via the Docker network

**Healthcheck:** `mysqladmin ping` — used by WordPress's `depends_on` condition.

---

### Redis

Minimal configuration. Redis is installed and started with default settings. No AOF/RDB persistence — the cache is ephemeral by design. WordPress regenerates the cache from the database after any Redis restart.

---

### FTP (vsftpd)

**Entrypoint:** `ftp-setup.sh`

**Key vsftpd.conf settings:**
```ini
chroot_local_user=YES        # Jail user inside their home directory
allow_writeable_chroot=YES   # Allow writes in chroot root
pasv_enable=YES              # Passive mode
pasv_min_port=21100
pasv_max_port=21110
pasv_address=<FTP_PASV_ADDRESS from .env>   # Configurable via environment variable
local_root=/var/www/html     # FTP root = WordPress root
```

The `pasv_address` is read from the `FTP_PASV_ADDRESS` environment variable (defaulting to `127.0.0.1`). Set it to the VM's actual IP in `.env` when connecting from outside the VM.

---

### Static Site

Minimal Dockerfile: copies `index.html` into `/var/www/static` volume. NGINX serves it via the `/static/` location block.

---

### Adminer

Adminer listens on port 8080 internally. The `proxy_redirect` directive in nginx.conf rewrites internal Adminer redirects to stay under `/adminer/`, preventing broken redirect loops.

---

### Portainer

Mounts the Docker socket to communicate with the Docker Engine:
```yaml
volumes:
  - /var/run/docker.sock:/var/run/docker.sock
  - portainer_data:/data
```

`portainer_data` is a local named volume (not bind-mounted) that stores Portainer's own configuration and user accounts. Portainer does NOT have any `ports:` in `docker-compose.yml` — it is accessed exclusively via NGINX's `/portainer/` proxy.

---

## Configuration Modification (Evaluation Scenario)

### Understanding the requirement

The evaluation sheet states: *"During the defense, the reviewer must ask the evaluated person to modify the configuration of one service (for example by changing the port it is using). After the change, the evaluated person must rebuild and restart the project. The service must remain accessible and functional with the new configuration."*

### How this works with a port-443-only architecture

In this project, port 443 is the only external entry point and must remain so (that is a hard requirement of the subject). "Changing a port" therefore means changing **internal service ports or routing paths** — which is exactly what "the port it is using" means. The external interface stays at 443 while the internal configuration changes.

This mirrors real-world production architecture: the public-facing load balancer port is fixed, while internal services are freely reconfigurable. The evaluator verifies that you understand the system well enough to make the change, rebuild, and demonstrate that the service still works.

---

### Scenario 1 — Change WordPress internal PHP-FPM port (9000 → 9001)

This is the most impactful demonstration: changing an actual service port end-to-end.

**Step 1 — Modify the WordPress Dockerfile** to configure PHP-FPM on port 9001:

In `srcs/requirements/wordpress/Dockerfile`, add a `RUN` instruction after PHP-FPM is installed:
```dockerfile
RUN sed -i 's/^listen = .*/listen = 9001/' /etc/php/7.4/fpm/pool.d/www.conf
```

**Step 2 — Edit `srcs/requirements/nginx/conf/nginx.conf`** to use the new port:
```nginx
# Change this line inside the location ~ \.php$ block:
fastcgi_pass    wordpress:9000;
# To:
fastcgi_pass    wordpress:9001;
```

**Step 3 — Rebuild and restart:**
```bash
make re
```

**Step 4 — Verify the change:**
```bash
# WordPress still loads through port 443
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/
# Expected: 200

# Confirm PHP-FPM is listening on 9001 inside the container
docker exec wordpress ss -tlnp | grep 9001
# Expected: shows PHP-FPM listening on port 9001
```

---

### Scenario 2 — Change the Adminer routing path (/adminer/ → /db/)

**Step 1 — Edit `srcs/requirements/nginx/conf/nginx.conf`:**
```nginx
# Change:
location /adminer/ {
    proxy_pass       http://adminer:8080/;
    proxy_redirect   http://adminer:8080/ /adminer/;
    ...
}

# To:
location /db/ {
    proxy_pass       http://adminer:8080/;
    proxy_redirect   http://adminer:8080/ /db/;
    ...
}
```

**Step 2 — Rebuild only NGINX (no data loss, no other containers affected):**
```bash
docker compose -f srcs/docker-compose.yml build nginx
docker compose -f srcs/docker-compose.yml up -d --no-deps nginx
```

**Step 3 — Verify:**
```bash
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/db/
# Expected: 200 — Adminer is now at /db/

curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/adminer/
# Expected: 404 — old path no longer works
```

---

### Scenario 3 — Change the Adminer internal port (8080 → 8181)

This changes the port Adminer's web server listens on, and updates NGINX accordingly.

**Step 1 — Edit Adminer's Dockerfile** to configure the web server on port 8181:
```dockerfile
# The exact change depends on your Adminer setup (PHP built-in server example):
CMD ["php", "-S", "0.0.0.0:8181", "-t", "/var/www/html"]
```

**Step 2 — Edit `srcs/requirements/nginx/conf/nginx.conf`:**
```nginx
# Change:
proxy_pass http://adminer:8080/;
proxy_redirect http://adminer:8080/ /adminer/;
# To:
proxy_pass http://adminer:8181/;
proxy_redirect http://adminer:8181/ /adminer/;
```

**Step 3 — Rebuild affected services:**
```bash
docker compose -f srcs/docker-compose.yml build adminer nginx
docker compose -f srcs/docker-compose.yml up -d --no-deps adminer nginx
```

**Step 4 — Verify:**
```bash
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/adminer/
# Expected: 200 — Adminer still works, now on internal port 8181
```

---

### Scenario 4 — Change the Static Site routing path (/static/ → /showcase/)

**Step 1 — Edit `srcs/requirements/nginx/conf/nginx.conf`:**
```nginx
# Change:
location /static/ {
    alias /var/www/static/;
    ...
}
# To:
location /showcase/ {
    alias /var/www/static/;
    ...
}
```

**Step 2 — Rebuild only NGINX:**
```bash
docker compose -f srcs/docker-compose.yml build nginx
docker compose -f srcs/docker-compose.yml up -d --no-deps nginx
```

**Step 3 — Verify:**
```bash
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/showcase/
# Expected: 200

curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/static/
# Expected: 404
```

---

### Quick reference for evaluation

| What the evaluator might ask | How to do it | Rebuild needed |
|---|---|---|
| Change WordPress PHP-FPM port | Edit Dockerfile + nginx.conf | `make re` |
| Change Adminer path | Edit nginx.conf | `--no-deps nginx` only |
| Change Adminer internal port | Edit Adminer Dockerfile + nginx.conf | `--no-deps adminer nginx` |
| Change static site path | Edit nginx.conf | `--no-deps nginx` only |
| Change Portainer path | Edit nginx.conf | `--no-deps nginx` only |
| Change MariaDB internal port | Edit init-db.sh + wp-setup.sh | `make re` |

After any change, always verify:
1. The service is still accessible at port 443 via its new path/port
2. The service functions correctly (Adminer can connect to DB, WordPress loads, etc.)
3. Other services are unaffected

---

## Secrets and Security

### How secrets flow into containers

1. Secret files are defined in `docker-compose.yml`:
   ```yaml
   secrets:
     db_password:
       file: ../secrets/db_password.txt
   ```

2. Services declare which secrets they need:
   ```yaml
   wordpress:
     secrets:
       - db_password
       - credentials
   ```

3. Docker mounts these as read-only files at `/run/secrets/<n>` inside the container:
   ```
   /run/secrets/db_password    ← content of secrets/db_password.txt
   /run/secrets/credentials    ← content of secrets/credentials.txt
   ```

4. Entrypoint scripts read them:
   ```bash
   DB_PASS=$(cat /run/secrets/db_password)
   WP_ADMIN_PASS=$(cat /run/secrets/credentials)
   ```

### Security checklist

```bash
# Verify secrets are NOT in environment variables
docker inspect wordpress | grep -i password
# Should show NO password values in the Env section

# Verify secrets are NOT in any Dockerfile
grep -r -i password srcs/requirements/
# Should show NO hardcoded passwords

# Verify .env and secrets are gitignored
git status
# Should NOT show srcs/.env or secrets/

# Verify no credentials in git history
git log --all --full-history -- secrets/
# Should show no results

# Verify port 443 is the only exposed web port
docker ps --format "{{.Ports}}" | grep "0.0.0.0"
# Should show ONLY :443 (and FTP ports 21/21100-21110)

# Verify HTTP is refused
curl http://jiezhang.42.fr
# Should fail — port 80 is not exposed
```

---

## Debugging Guide

### Container does not start

```bash
docker compose -f srcs/docker-compose.yml logs <service>
docker inspect <container> | grep -A 5 '"State"'
```

### WordPress shows 502 Bad Gateway

PHP-FPM is not responding. Check:
```bash
docker exec wordpress ps aux | grep php-fpm   # Is PHP-FPM running?
docker logs wordpress | tail -20               # Any errors?
docker exec wordpress ls /run/php/             # Does the pid file exist?
```

### "404 Not Found" on /adminer/ or /portainer/

1. The trailing slash is required — check you are using `https://jiezhang.42.fr/adminer/`
2. Verify NGINX is running: `docker ps`
3. Check NGINX config is correct: `docker exec nginx nginx -t`
4. Check NGINX logs: `make logs s=nginx`

### MariaDB container exits immediately

```bash
docker logs mariadb | tail -30

# Check if data directory has correct permissions
docker exec mariadb ls -la /var/lib/mysql

# If data is corrupted, full reset:
make fclean && make
```

### Redis connection refused from WordPress

```bash
docker exec redis redis-cli ping              # Should return PONG
docker exec wordpress wp redis status --allow-root --path=/var/www/html
```

### Portainer not loading correctly

Portainer uses WebSocket for live features. Check:
```bash
# WebSocket headers must be in nginx.conf /portainer/ block
grep -A 10 "portainer" srcs/requirements/nginx/conf/nginx.conf
# Must show: proxy_http_version 1.1, Upgrade, Connection headers

docker logs portainer | tail -20
```

If the page is blank or broken, try a different browser. Some browser extensions block WebSocket.

### Volumes not mounting correctly

```bash
# Verify host directories exist
ls -la /home/jiezhang/data/

# Verify volume configuration
docker volume inspect inception_wordpress

# If "device" path is wrong or missing, recreate:
make fclean && make
```

### Check all container exit codes

```bash
docker ps -a -q | xargs -n1 -I {} sh -c 'echo -n "{} "; docker inspect -f "{{.Name}} {{.State.Status}} {{.State.ExitCode}}" {}'
```

A non-zero exit code means the container's PID 1 process exited with an error. Check logs for that container.

### Inspect the Docker network

```bash
docker network inspect inception_inception-network
# Shows all connected containers and their IPs

# Test inter-container connectivity
docker exec wordpress curl -s http://adminer:8080 | head -5
docker exec nginx curl -s http://adminer:8080 | head -5
docker exec nginx curl -sk https://portainer:9443 | head -5
```