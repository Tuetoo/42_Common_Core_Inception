# Inception — Docker Infrastructure Project

*This project has been created as part of the 42 curriculum by jiezhang.*

---

## Table of Contents

1. [Description](#description)
2. [Project Description — Docker Deep Dive](#project-description--docker-deep-dive)
   - [What is Docker?](#what-is-docker)
   - [Docker Image](#docker-image)
   - [Dockerfile](#dockerfile)
   - [Docker Container vs Docker Image](#docker-container-vs-docker-image)
   - [Docker Compose](#docker-compose)
   - [Docker Network](#docker-network)
   - [Docker Volumes](#docker-volumes)
   - [Docker vs Virtual Machines](#docker-vs-virtual-machines)
   - [Docker Secrets vs Environment Variables](#docker-secrets-vs-environment-variables)
   - [Docker Network vs Host Network](#docker-network-vs-host-network)
   - [Docker Volumes vs Bind Mounts](#docker-volumes-vs-bind-mounts)
3. [Architecture & Directory Structure](#architecture--directory-structure)
4. [Port Architecture — Port 443 Only](#port-architecture--port-443-only)
5. [Services Overview](#services-overview)
6. [Instructions](#instructions)
7. [Evaluation Preparation](#evaluation-preparation)
8. [Resources](#resources)
9. [Conclusion](#conclusion)

---

## Description

**Inception** is a system administration project from the 42 curriculum. Its goal is to build a complete, production-grade web infrastructure entirely using Docker and Docker Compose, deployed inside a virtual machine.

Each service runs in its own dedicated container. All containers are built from custom Dockerfiles based on Debian Bullseye (penultimate stable version). No pre-built images from DockerHub are used (except the base OS). All services communicate over a private Docker bridge network. Sensitive credentials are managed via Docker Secrets, never hardcoded.

The infrastructure serves a fully functional WordPress website accessible at `https://jiezhang.42.fr`, with bonus services including Redis caching, FTP access, a static site, Adminer (database UI), and Portainer (container management).

**Port 443 is the only port exposed to the host for all web traffic.** All web services — WordPress, Adminer, Static Site, and Portainer — are accessible through NGINX using URL path routing under `https://jiezhang.42.fr`. The FTP service retains its dedicated ports (21 and 21100-21110) because FTP is a separate binary protocol that cannot be proxied over HTTPS — this is explicitly permitted by the subject for bonus services.

---

## Project Description — Docker Deep Dive

### What is Docker?

Docker is a **containerisation platform** that packages an application together with all its dependencies — libraries, runtime, configuration files, and system tools — into a single, portable unit called a **container**.

Before Docker, every developer had to manually install and configure services on their own machine. This caused a classic problem: *"It works on my machine but not yours."* Different operating systems, different library versions, and conflicting dependencies made collaboration and deployment painful.

Docker solves this by providing:

- **Isolation** — each service runs in its own environment, with no conflicts between services
- **Portability** — a container built on one machine runs identically on any other machine that has Docker
- **Standardisation** — Docker commands are the same regardless of the underlying OS or service
- **Reproducibility** — a Dockerfile is a script that builds the exact same environment every time

**How Docker relates to this project:**
In Inception, each service (NGINX, WordPress, MariaDB, Redis, etc.) is containerised separately. They are built from custom Dockerfiles, communicate over a Docker network, and persist their data in Docker volumes. Running `make` builds and starts the entire infrastructure in one command.

---

### Docker Image

A Docker **image** is an **immutable, read-only template** that defines everything needed to run a service. Think of it like a blueprint or a snapshot — it contains the OS layer, installed packages, configuration files, and the startup command.

Key points:

- Images are **layered**: each instruction in a Dockerfile adds a new layer on top of the previous one. Unchanged layers are cached, making rebuilds fast.
- Images are **immutable**: you never modify an image directly; you rebuild it from its Dockerfile.
- Multiple containers can be launched from the same image simultaneously. Docker stores only one copy of the image in memory — each container gets its own thin read/write layer on top.
- Images are identified by **name and tag** (e.g., `nginx:1.25`, `debian:bullseye`). The `latest` tag is forbidden in this project because it is non-deterministic.

**Image vs Container analogy:**
> An image is like a class definition in object-oriented programming. A container is an instance of that class. You can create many containers (instances) from one image (class), and each runs independently.

---

### Dockerfile

A **Dockerfile** is a plain-text file containing step-by-step instructions for building a Docker image. The Docker engine reads this file top-to-bottom and executes each instruction to produce the final image.

**Key Dockerfile instructions used in this project:**

| Instruction | Purpose |
|---|---|
| `FROM debian:bullseye` | Sets the base image (mandatory first instruction) |
| `RUN apt-get install ...` | Executes shell commands during image build (installs packages) |
| `COPY <src> <dest>` | Copies files from the host into the image |
| `ARG <name>` | Declares a build-time variable (e.g., `BUILD_LOGIN`) |
| `ENV <key>=<value>` | Sets environment variables inside the container |
| `EXPOSE <port>` | Documents which port the service listens on |
| `ENTRYPOINT ["script.sh"]` | Defines the command that runs when the container starts (PID 1) |

**Critical rules enforced in this project:**
- No passwords in Dockerfiles
- No `tail -f`, `sleep infinity`, or infinite loops as entrypoints
- No background processes (`nginx & bash`) in entrypoints
- Each service has exactly one Dockerfile
- `FROM` must specify the penultimate stable Debian or Alpine version

**Example — MariaDB Dockerfile structure:**
```dockerfile
FROM debian:bullseye
RUN apt-get update && apt-get install -y mariadb-server ...
COPY tools/init-db.sh /init-db.sh
RUN chmod +x /init-db.sh
ENTRYPOINT ["/init-db.sh"]
```

The `ENTRYPOINT` script runs as **PID 1** inside the container. This is important: PID 1 is the process that the kernel monitors. When it exits, the container stops. Using `exec` at the end of an entrypoint script (e.g., `exec mysqld`) replaces the shell process with the service process, making the service PID 1 and enabling proper signal handling.

---

### Docker Container vs Docker Image

| Aspect | Docker Image | Docker Container |
|---|---|---|
| Definition | Immutable blueprint/template | Running instance of an image |
| State | Static, read-only | Dynamic, has read/write layer |
| Lifecycle | Built once, reused many times | Created, started, stopped, removed |
| Storage | Shared across containers | Own thin R/W layer |
| Analogy | A recipe | A meal prepared from the recipe |

When a container is created from an image, Docker adds a **thin read/write layer** on top of the image's read-only layers. Any file modifications made inside the container happen in this layer. When the container is removed, this layer is deleted — which is why **volumes** are essential for data persistence.

---

### Docker Compose

**Docker Compose** is a tool for defining and running **multi-container applications** using a single YAML configuration file (`docker-compose.yml`).

**Why not put everything in one container?**
Because separation of concerns applies to infrastructure too. If WordPress and MariaDB share one container, a MariaDB update might break WordPress. You also cannot scale or restart individual services independently. Separate containers mean isolated failure domains — if Redis crashes, WordPress keeps running (it just won't cache).

**Docker Compose vs plain `docker run` commands:**

Without Docker Compose, launching this project would require running approximately 8 `docker run` commands manually, each with multiple flags (`-d`, `-p`, `-v`, `-e`, `--network`, `--name`, `--restart`, `--secret`...). You would also need to manually create the network, create volumes, and manage startup order.

With Docker Compose, a single `docker compose up --build -d` reads `docker-compose.yml` and:
1. Creates the Docker network automatically
2. Creates all named volumes
3. Builds all images from their Dockerfiles
4. Starts all containers in dependency order (`depends_on`)
5. Mounts secrets and volumes
6. Sets environment variables from `.env`

**Key `docker-compose.yml` fields used in this project:**

```yaml
services:
  wordpress:
    build: ./requirements/wordpress   # path to Dockerfile
    image: wordpress                  # name for the built image (= service name)
    container_name: wordpress         # container name
    restart: always                   # restart policy on crash
    volumes:
      - wordpress:/var/www/html       # named volume mount
    networks:
      - inception-network             # attach to custom network
    depends_on:
      mariadb:
        condition: service_healthy    # wait for MariaDB healthcheck to pass
      redis:
        condition: service_started    # wait for Redis to start
    env_file: .env                    # load non-sensitive environment variables
    secrets:
      - db_password                   # inject secret as /run/secrets/db_password
      - credentials
```

**Essential Docker Compose commands:**

```bash
docker compose up --build -d     # Build images and start all containers (detached)
docker compose down              # Stop and remove containers + network
docker compose ps                # Show running containers and their status
docker compose logs -f nginx     # Follow logs for a specific service
docker compose stop              # Stop containers (data preserved)
docker compose start             # Restart stopped containers
```

---

### Docker Network

A **Docker network** is a virtual network that allows containers to communicate with each other and with the outside world. Docker provides DNS resolution within custom networks, so containers can reach each other by their **service name** (e.g., `wordpress` can connect to `mariadb` simply by using the hostname `mariadb`).

**The three default Docker network drivers:**

| Driver | Description | Used in this project? |
|---|---|---|
| `bridge` | Containers share an isolated network; communicate by IP or name (custom networks only) | Yes — `inception-network` |
| `host` | Container shares the host's network interface directly | Forbidden by subject |
| `none` | No network interface; fully isolated | Not used |

**Why a custom bridge network is mandatory:**
The default bridge network (`docker0`) does **not** provide DNS resolution by service name. Only user-defined bridge networks support container-name DNS. This is why the subject forbids `network: host` and requires an explicit `networks:` section.

All 8 services are attached to `inception-network`. NGINX is the only service with a port exposed to the host (443). All inter-service communication (e.g., WordPress → MariaDB, WordPress → Redis, NGINX → Adminer) happens inside the Docker network, invisible from outside.

**Why `--link` and `links:` are forbidden:**
`--link` is a legacy feature replaced by user-defined networks. It was deprecated because it created implicit dependencies and did not scale. User-defined networks are the modern, correct approach.

---

### Docker Volumes

**The problem without volumes:**
A container's filesystem is ephemeral. When a container is removed (e.g., after `docker compose down`), all data written inside it is lost. For a database, this would mean losing all WordPress posts, users, and settings every time the stack restarts.

**What a Docker volume does:**
A Docker volume is a **persistent storage mechanism** managed by Docker. It maps a directory inside the container to a location on the host filesystem. Data written to this directory survives container removal and restart.

```
Host machine:                           Container:
/home/jiezhang/data/mariadb    ←→      /var/lib/mysql
/home/jiezhang/data/wordpress  ←→      /var/www/html
/home/jiezhang/data/static     ←→      /var/www/static
```

**Volume lifecycle:**
1. Data is written inside the container at `/var/lib/mysql`
2. Docker writes it to `/home/jiezhang/data/mariadb` on the host
3. Container is stopped or removed
4. Data remains at `/home/jiezhang/data/mariadb` on the host
5. New container starts, volume remounts — data is immediately available again

**Useful volume commands:**
```bash
docker volume ls                         # List all Docker volumes
docker volume inspect inception_mariadb  # Inspect a specific volume
docker volume rm inception_mariadb       # Remove a specific volume (container must be stopped)
```

---

### Docker vs Virtual Machines

**How a computer works:**
```
Applications
    ↕
  Kernel  ← manages hardware resources (CPU, RAM, I/O, Network)
    ↕
 Hardware
```

**Virtual Machine architecture:**
```
VM Application
VM OS (full kernel + userspace)    ← GBs of disk, minutes to start
─────────────────────────────────
Hypervisor (VMware, VirtualBox...)
Host OS + Host Kernel
Hardware
```

A VM emulates **an entire computer**, including its own kernel. This is why VMs are large (GBs), slow to start (minutes), and require significant resources.

**Docker architecture:**
```
Container Application
Container userspace (app layer only) ← MBs of disk, seconds to start
─────────────────────────────────────
Docker Engine (shares host kernel)
Host OS + Host Kernel
Hardware
```

Docker only virtualises the **application layer**. It reuses the host's kernel via Linux namespaces and cgroups. This is why Docker containers are small (MBs), start in seconds, and are extremely resource-efficient.

**Comparison table:**

| Feature | Docker Container | Virtual Machine |
|---|---|---|
| Image size | Megabytes | Gigabytes |
| Startup time | Seconds | Minutes |
| OS kernel | Shared with host | Own isolated kernel |
| Isolation level | Process-level (namespaces + cgroups) | Hardware-level (hypervisor) |
| Portability | Very high | Medium |
| Security isolation | Good (not hardware-level) | Stronger (fully separate kernel) |
| Resource overhead | Very low | High |
| Best use case | Microservices, CI/CD, dev environments | Full OS isolation, security-critical systems |

**Why does Inception still use a VM?**
The subject requires the project to run inside a virtual machine. This is both for safety (the project's Docker operations do not affect the school machine) and for realism — in production, Docker typically runs inside a cloud VM (e.g., AWS EC2, GCP Compute Engine). This project simulates that real-world architecture.

---

### Docker Secrets vs Environment Variables

Both inject configuration into containers, but they serve different purposes and have different security properties.

**Environment Variables (`.env` file):**

```bash
# srcs/.env — non-sensitive configuration
DOMAIN_NAME=jiezhang.42.fr
MYSQL_DATABASE=wordpress
MYSQL_USER=wpuser
WP_TITLE=Inception by jiezhang
WP_ADMIN_USER=jiezhang
WP_ADMIN_EMAIL=jiezhang@student.42.fr
WP_USER=editor42
WP_USER_EMAIL=editor@student.42.fr
FTP_USER=ftpuser
```

- Loaded by Docker Compose via `env_file: .env`
- Available as standard environment variables inside containers
- **Non-sensitive data only** — env vars can be seen with `docker inspect` or by any process inside the container
- `.env` must be listed in `.gitignore` and never committed

**Docker Secrets:**

```yaml
# docker-compose.yml
secrets:
  db_password:
    file: ../secrets/db_password.txt
```

```bash
# Reading a secret inside a container's entrypoint script:
DB_PASS=$(cat /run/secrets/db_password)
```

- Secret files are mounted as read-only files at `/run/secrets/<name>` inside the container
- **For sensitive data** — database passwords, admin credentials
- Never exposed as environment variables (not visible in `docker inspect` env section)
- The `secrets/` directory must be listed in `.gitignore` and never committed

**Summary:**

| | Environment Variables | Docker Secrets |
|---|---|---|
| Data type | Non-sensitive config | Passwords, API keys, credentials |
| Storage in container | As env var (visible to all processes) | As file at `/run/secrets/` (read-only) |
| Visible in `docker inspect` | Yes | No |
| Used for | Domain name, DB name, WP title, usernames | DB passwords, admin passwords |

---

### Docker Network vs Host Network

| | Docker Network (bridge) | Host Network |
|---|---|---|
| Container IP | Own IP inside Docker subnet | Shares host's IP |
| Port conflicts | No — containers use internal IPs | Yes — cannot reuse host ports |
| DNS resolution | Yes (by container service name) | No Docker DNS |
| Security | Isolated from host network | Fully exposed to host network |
| Performance | Slight overhead (NAT translation) | Maximum (no NAT) |
| Used in this project | Required | Forbidden |

**Why `network: host` is forbidden in this project:**
Using `network: host` would expose every container directly on the host's network interface. This eliminates isolation — any port conflict between containers would cause failures. It also bypasses the Docker network security model. The subject mandates that NGINX be the **only** entry point at port 443, which requires all other services to remain isolated inside the Docker network.

---

### Docker Volumes vs Bind Mounts

Both allow a host directory to be accessible inside a container, but they work differently:

**Named Volumes (used for MariaDB, WordPress, and static data):**
```yaml
volumes:
  wordpress:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/jiezhang/data/wordpress
```

- Managed by Docker (listed in `docker volume ls`, inspectable with `docker volume inspect`)
- Docker creates and manages the directory lifecycle
- Survive `docker compose down`; destroyed only with `docker compose down -v` or `docker volume rm`
- **Preferred for production data** (databases, application files)
- Evaluators verify volumes with `docker volume inspect` — the output must show the path under `/home/jiezhang/data/`

**Bind Mounts (forbidden for mandatory volumes by the subject):**
```yaml
volumes:
  - /home/jiezhang/data/wordpress:/var/www/html   # This is a bind mount — forbidden
```

- Directly maps a host directory into the container — no Docker management
- Not tracked by `docker volume ls`
- Tightly couples the container to a specific host path

**Why the subject forbids bind mounts for mandatory volumes:**
Named volumes give Docker full lifecycle control. They are portable and manageable with standard Docker commands. Bind mounts tightly couple the container to a specific host path, reducing portability and bypassing Docker's volume management layer.

**Note on this project's implementation:**
The volumes here use named volumes with `driver_opts` that specify a bind `device`. This gives both Docker management (satisfying `docker volume inspect`) AND the required host path (`/home/jiezhang/data/`).

---

## Architecture & Directory Structure

```
Inception/                          ← Repository root
├── Makefile                        ← Build and management commands
├── secrets/                        ← Secret files (in .gitignore — never committed)
│   ├── credentials.txt             ← WordPress admin + FTP password
│   ├── db_password.txt             ← MariaDB application user password
│   └── db_root_password.txt        ← MariaDB root password
└── srcs/                           ← All Docker configuration
    ├── .env                        ← Environment variables (in .gitignore)
    ├── docker-compose.yml          ← Full stack definition (8 services)
    └── requirements/
        ├── nginx/
        │   ├── Dockerfile
        │   └── conf/nginx.conf     ← Single server block on port 443 only
        ├── wordpress/
        │   ├── Dockerfile
        │   └── tools/wp-setup.sh
        ├── mariadb/
        │   ├── Dockerfile
        │   └── tools/init-db.sh
        └── bonus/
            ├── redis/
            │   └── Dockerfile
            ├── ftp/
            │   ├── Dockerfile
            │   └── tools/ftp-setup.sh
            ├── static-site/
            │   ├── Dockerfile
            │   └── www/index.html
            ├── adminer/
            │   └── Dockerfile
            └── portainer/
                └── Dockerfile
```

**Why this structure?**
The subject requires all configuration files inside `srcs/`. Secrets are kept outside `srcs/` in `secrets/` so they are never accidentally committed. Each service has its own subdirectory with exactly one Dockerfile — this satisfies the rule that each Docker image must have the same name as its service. The `bonus/` subdirectory groups bonus services cleanly without polluting the mandatory service directories.

---

## Port Architecture — Port 443 Only

### Design principle

The subject states: *"Your NGINX container must be the only entrypoint into your infrastructure via the port 443 only."*

This means **only port 443 is exposed to the host** for all web services. All bonus web services (Adminer, Static Site, Portainer) are accessible through **URL path routing** inside the single NGINX server block on port 443.

### How it works

```
Browser → https://jiezhang.42.fr/             → NGINX :443 → WordPress (FastCGI :9000)
Browser → https://jiezhang.42.fr/adminer/     → NGINX :443 → Adminer (:8080 internal)
Browser → https://jiezhang.42.fr/static/      → NGINX :443 → Static files (volume)
Browser → https://jiezhang.42.fr/portainer/   → NGINX :443 → Portainer (:9443 internal)
FTP client → jiezhang.42.fr:21                → FTP container (protocol exception)
```

### Port exposure summary

| Service | External port | Internal port | Justification |
|---|---|---|---|
| nginx | **443 only** | 443 | Only entry point — mandatory requirement |
| wordpress | none | 9000 (FastCGI) | Internal only — NGINX proxies to it |
| mariadb | none | 3306 | Internal only — only WordPress connects |
| redis | none | 6379 | Internal only — only WordPress connects |
| adminer | none | 8080 | Internal only — NGINX proxies `/adminer/` |
| static-site | none | — | Internal only — NGINX serves `/static/` |
| portainer | none | 9443 | Internal only — NGINX proxies `/portainer/` |
| ftp | 21, 21100-21110 | 21, 21100-21110 | FTP protocol cannot be proxied over HTTPS |

### nginx.conf — single server block

```nginx
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name jiezhang.42.fr;

    ssl_certificate     /etc/ssl/certs/nginx-selfsigned.crt;
    ssl_certificate_key /etc/ssl/private/nginx-selfsigned.key;
    ssl_protocols       TLSv1.2 TLSv1.3;
    ssl_ciphers         HIGH:!aNULL:!MD5;

    # WordPress at /
    root  /var/www/html;
    index index.php index.html;
    location / { try_files $uri $uri/ /index.php?$args; }
    location ~ \.php$ {
        include         fastcgi_params;
        fastcgi_pass    wordpress:9000;
        fastcgi_param   SCRIPT_FILENAME $document_root$fastcgi_script_name;
    }

    # Adminer at /adminer/
    location /adminer/ {
        proxy_pass       http://adminer:8080/;
        proxy_redirect   http://adminer:8080/ /adminer/;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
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
        proxy_http_version  1.1;
        proxy_set_header    Upgrade    $http_upgrade;
        proxy_set_header    Connection "upgrade";
        proxy_set_header    Host $host;
        proxy_ssl_verify    off;
    }
}
```

### Why FTP keeps its ports

FTP (File Transfer Protocol) is a binary protocol that cannot be tunnelled through an HTTPS connection. The subject explicitly allows bonus services to open additional ports: *"To complete the bonus part, you have the possibility to set up extra services. In this case, you may open more ports to suit your needs."* FTP is a bonus service — its ports (21 and passive 21100-21110) are therefore a justified and explicitly permitted exception.

---

## Services Overview

This project runs **8 services**, each in its own container, all connected to the same Docker bridge network (`inception-network`).

### Infrastructure Diagram

```
                    ┌──────────────────────────────────────────────────────┐
                    │              Docker Network: inception-network       │
                    │                                                      │
  Internet          │  ┌───────────────────────────────────────────────┐   │
    │               │  │                    nginx                      │   │
    └─── :443 ─────►│  │  (The ONLY port exposed to the host)          │   │
                    │  └────┬────────────┬──────────┬──────────────────┘   │
                    │       │            │          │                      │
                    │  FastCGI      /adminer/  /static/  /portainer/       │
                    │  :9000        :8080       volume    :9443            │
                    │       │            │          │          │           │
                    │       ▼            ▼          ▼          ▼           │
                    │  ┌─────────┐ ┌─────────┐ ┌────────┐ ┌──────────┐     │
                    │  │wordpress│ │ adminer │ │static- │ │portainer │     │
                    │  │ php-fpm │ │  :8080  │ │  site  │ │  :9443   │     │
                    │  └────┬────┘ └─────────┘ └────────┘ └──────────┘     │
                    │  :3306│  :6379                                       │
                    │       ▼    ▼                                         │
                    │  ┌─────────┐ ┌───────┐                               │
                    │  │ mariadb │ │ redis │                               │
                    │  └─────────┘ └───────┘                               │
                    │                                                      │
  Internet          │  ┌──────────────────────────────┐                    │
    └── :21 ───────►│  │  ftp  (bonus — FTP protocol  │                    │
    └── :21100-110─►│  │  exception, not HTTP/HTTPS)  │                    │
                    │  └──────────────────────────────┘                    │
                    └──────────────────────────────────────────────────────┘

  Volumes (on host /home/jiezhang/data/):
    wordpress ←→ /var/www/html   (shared: nginx + wordpress + ftp)
    mariadb   ←→ /var/lib/mysql
    static    ←→ /var/www/static (shared: nginx + static-site)
```

---

### 1. NGINX — Sole Entry Point (Port 443)

**Container:** `nginx` | **Only exposed port:** 443

NGINX is the **sole entry point** into the infrastructure. It performs TLS termination and routes all requests by URL path. HTTP (port 80) is not exposed.

- `https://jiezhang.42.fr/` → WordPress via FastCGI to `wordpress:9000`
- `https://jiezhang.42.fr/adminer/` → Adminer via proxy to `adminer:8080`
- `https://jiezhang.42.fr/static/` → Static files from `/var/www/static`
- `https://jiezhang.42.fr/portainer/` → Portainer via WebSocket-enabled proxy to `portainer:9443`

TLSv1.2 and TLSv1.3 only. Certificate is self-signed (generated at build time). A browser security warning is expected — this is acceptable per the subject.

---

### 2. WordPress + PHP-FPM — Content Management System

**Container:** `wordpress` | **No ports exposed to host** | Internal: port 9000 (FastCGI)

WordPress is a PHP-based CMS. It runs **without NGINX** — PHP-FPM (FastCGI Process Manager) handles PHP execution and listens on port 9000. NGINX connects via FastCGI — no HTTP between NGINX and WordPress.

**`wp-setup.sh` setup sequence:**
1. Waits for MariaDB to be healthy (up to 60 attempts × 3 seconds)
2. Downloads WordPress core (first run only, guarded by `wp-config.php` check)
3. Creates `wp-config.php` with database credentials from secrets
4. Installs WordPress (admin username, password, title, URL)
5. Creates a second editor user
6. Installs and activates the `redis-cache` plugin
7. Configures `WP_REDIS_HOST=redis` and `WP_REDIS_PORT=6379` in `wp-config.php`
8. Waits for Redis to respond to `PING`
9. Enables Redis object caching
10. Fixes file ownership (`www-data:www-data`)
11. Launches `php-fpm7.4 -F -R` as PID 1

**Admin account:** Username does NOT contain "admin" or "Admin" (mandatory requirement). Credentials are loaded from `/run/secrets/credentials`.

---

### 3. MariaDB — Relational Database

**Container:** `mariadb` | **No ports exposed to host** | Internal: port 3306

MariaDB stores all WordPress data: posts, pages, users, settings, plugins, and comments. It is the only service with a **healthcheck**:

```yaml
healthcheck:
  test: ["CMD", "mysqladmin", "ping", "-h", "localhost", "--silent"]
  interval: 5s
  timeout: 3s
  retries: 20
  start_period: 10s
```

WordPress's `depends_on` waits for this healthcheck to pass before starting.

**`init-db.sh` initialisation sequence:**
1. Initialises a fresh data directory with `mysql_install_db` (first run only)
2. Starts a temporary instance without networking (`--skip-networking`)
3. Sets the root password, creates the application database and user
4. Shuts down the temporary instance
5. Starts the production instance: `exec mysqld --user=mysql --bind-address=0.0.0.0`

**Volume:** `/var/lib/mysql` persists all database files at `/home/jiezhang/data/mariadb`.

---

### 4. Redis — Object Cache (Bonus)

**Container:** `redis` | **No ports exposed to host** | Internal: port 6379

Redis is an in-memory key-value store used as a **WordPress object cache**. When WordPress queries the database, the result is stored in Redis. Subsequent identical queries are served from Redis without hitting MariaDB — reducing database load and improving page load times.

The WordPress `redis-cache` plugin connects to `redis:6379` and transparently caches all WordPress object cache operations. If Redis restarts, the cache clears but WordPress rebuilds it automatically.

---

### 5. FTP Server — File Access (Bonus)

**Container:** `ftp` | **Exposed ports:** 21 (control), 21100-21110 (passive data)

The FTP service (`vsftpd`) provides FTP access to the WordPress volume (`/var/www/html`). Users are chroot-jailed inside `/var/www/html`. The passive address is configurable via `FTP_PASV_ADDRESS` in `.env`.

FTP cannot be proxied through HTTPS — its ports are a justified exception per the subject's bonus section.

---

### 6. Static Site — Showcase Page (Bonus)

**Container:** `static-site` | **No ports exposed to host**

A pure HTML/CSS page (no PHP, as required by the subject). Content is written to `/var/www/static` (backed by a named volume), from which NGINX serves it at `https://jiezhang.42.fr/static/`.

---

### 7. Adminer — Database Administration UI (Bonus)

**Container:** `adminer` | **No ports exposed to host** | Internal: port 8080

Adminer is a lightweight PHP database administration UI. NGINX proxies `https://jiezhang.42.fr/adminer/` → `http://adminer:8080/` inside the Docker network.

**Login details:**
- System: MySQL | Server: `mariadb` | Username: `wpuser` | Database: `wordpress`
- Password: from `secrets/db_password.txt`

---

### 8. Portainer — Container Management UI (Bonus)

**Container:** `portainer` | **No ports exposed to host** | Internal: port 9443

Portainer provides a web-based GUI for managing all Docker resources. NGINX proxies `https://jiezhang.42.fr/portainer/` → `https://portainer:9443/` with WebSocket support for live logs and console. It mounts the Docker socket to communicate with the Docker Engine.

Portainer was chosen as the free-choice bonus because it gives immediate visibility into all 8 containers and makes debugging easier during evaluation.

---

## Instructions

### Prerequisites

- A Linux virtual machine (Debian or Ubuntu recommended)
- Docker Engine: `curl -fsSL https://get.docker.com | sh`
- `make` and `openssl` installed
- At least 4 GB RAM and 20 GB disk space

### Setup

**1. Clone the repository**
```bash
git clone <repository-url> Inception
cd Inception
```

**2. Create the secrets files**
```bash
mkdir -p secrets
echo "WpDbPass42!"   > secrets/db_password.txt
echo "RootDbPass42!" > secrets/db_root_password.txt
echo "WpAdmin42!"    > secrets/credentials.txt
```

**3. Create the `.env` file**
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

**4. Configure the domain name**
```bash
make setup-hosts
# Adds "127.0.0.1 jiezhang.42.fr" to /etc/hosts
```

**5. Build and launch**
```bash
make
```

### Service URLs (all via port 443)

| Service | URL |
|---|---|
| WordPress site | `https://jiezhang.42.fr/` |
| WordPress admin panel | `https://jiezhang.42.fr/wp-admin` |
| Adminer (database UI) | `https://jiezhang.42.fr/adminer/` |
| Static site | `https://jiezhang.42.fr/static/` |
| Portainer | `https://jiezhang.42.fr/portainer/` |
| FTP | FTP client → `jiezhang.42.fr:21` |

### Makefile Commands

```bash
make              # Build images and start all containers
make stop         # Stop containers (data preserved)
make start        # Restart stopped containers
make down         # Remove containers and network (data preserved)
make re           # Full rebuild (down + all)
make clean        # Remove containers, images, and volumes
make fclean       # Remove everything including host data directories
make rebuild      # Full clean + rebuild
make ps           # Show container status
make logs         # Show all logs
make logs s=nginx # Show logs for a specific service
make setup-hosts  # Add domain to /etc/hosts
```

---

## Evaluation Preparation

### How Docker and Docker Compose Work

**Docker** builds and runs isolated containers from Dockerfiles. The Docker Engine (daemon `dockerd`) manages container lifecycle. The Docker CLI sends commands to the Engine via a Unix socket.

**Docker Compose** reads `docker-compose.yml` and orchestrates multiple containers as a unified application. It handles network creation, volume creation, environment injection, secret mounting, and startup ordering.

### The Difference: Image with vs without Docker Compose

**Without Docker Compose**, you manually run `docker build` then `docker run` with all options on the command line. There is no automatic network, no dependency ordering, no shared `.env`.

**With Docker Compose**, the image is defined inside a service block. Docker Compose builds it, names it after the service (mandatory — image name equals service name), connects it to the project network automatically, and applies all configuration from the YAML file. One command starts the entire stack.

### The Benefit of Docker Compared to VMs

Docker containers are smaller (MBs vs GBs), faster to start (seconds vs minutes), and use far fewer resources because they share the host kernel. A VM needs a full OS (kernel + userspace), while a container needs only its application layer. For deploying microservices, Docker is far more practical than running one VM per service.

### Why This Directory Structure?

- `Makefile` at root: single entry point for all operations
- `secrets/` at root (outside `srcs/`): easily gitignored, separate from Docker config
- `srcs/` contains all Docker configuration: clean separation of code and secrets
- `srcs/.env` next to `docker-compose.yml`: Docker Compose auto-loads it
- One subdirectory per service: each has exactly one Dockerfile, image name equals service name
- `bonus/` groups bonus services without polluting mandatory service directories

### Configuration Modification During Evaluation

The evaluation sheet requires that the evaluator ask you to **modify the configuration of one service** — for example changing a port — and then rebuild and verify it still works.

**In a port-443-only architecture, "changing a port" means changing internal ports or routing paths.** This is completely valid because the subject says "changing the port *it is using*" — internal service ports count. Here are concrete examples you can use:

#### Example A — Change WordPress PHP-FPM internal port (9000 → 9001)

This demonstrates changing an actual service port end-to-end.

**Step 1 — Edit the WordPress Dockerfile** to configure PHP-FPM on port 9001:
```bash
# In srcs/requirements/wordpress/Dockerfile, add or edit:
RUN sed -i 's/^listen = .*/listen = 9001/' /etc/php/7.4/fpm/pool.d/www.conf
```

**Step 2 — Edit `nginx.conf`** to proxy to the new port:
```nginx
# Change:
fastcgi_pass    wordpress:9000;
# To:
fastcgi_pass    wordpress:9001;
```

**Step 3 — Rebuild and restart:**
```bash
make re
```

**Step 4 — Verify:**
```bash
curl -k https://jiezhang.42.fr/
# WordPress still loads — confirming the new internal port works
docker exec wordpress ss -tlnp | grep 9001
# Shows PHP-FPM listening on 9001
```

#### Example B — Change the Adminer internal routing path (/adminer/ → /db/)

This demonstrates changing the URL path used by a service.

**Step 1 — Edit `nginx.conf`:**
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

**Step 2 — Rebuild only NGINX (no data loss):**
```bash
docker compose -f srcs/docker-compose.yml build nginx
docker compose -f srcs/docker-compose.yml up -d --no-deps nginx
```

**Step 3 — Verify:**
```bash
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/db/
# Expected: 200 — Adminer is now accessible at /db/
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/adminer/
# Expected: 404 — old path no longer works
```

#### Example C — Change the Adminer internal port (8080 → 8181)

This changes the port Adminer listens on inside the container, and updates NGINX accordingly.

**Step 1 — Edit Adminer's Dockerfile** to listen on 8181:
```dockerfile
# Change the CMD or configuration so Adminer's web server uses 8181
```

**Step 2 — Edit `nginx.conf`:**
```nginx
# Change:
proxy_pass http://adminer:8080/;
# To:
proxy_pass http://adminer:8181/;
```

**Step 3 — Rebuild:**
```bash
make re
```

**Step 4 — Verify:**
```bash
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/adminer/
# Expected: 200 — Adminer still works, now on internal port 8181
```

> **Key point for the evaluator:** In this architecture, the external interface (port 443) never changes — that is the mandatory requirement. What changes is the internal service configuration. This is exactly how production infrastructure works: the public-facing load balancer port stays constant, while internal services can be reconfigured freely.

---

## Resources

### Official Documentation
- [Docker Documentation](https://docs.docker.com/)
- [Docker Compose Reference](https://docs.docker.com/compose/compose-file/)
- [Dockerfile Reference](https://docs.docker.com/reference/dockerfile/)
- [Docker Volumes](https://docs.docker.com/storage/volumes/)
- [Docker Networks](https://docs.docker.com/network/)
- [Docker Secrets](https://docs.docker.com/engine/swarm/secrets/)
- [NGINX Documentation](https://nginx.org/en/docs/)
- [NGINX `proxy_pass` module](https://nginx.org/en/docs/http/ngx_http_proxy_module.html)
- [MariaDB Documentation](https://mariadb.com/kb/en/documentation/)
- [WordPress WP-CLI](https://developer.wordpress.org/cli/commands/)
- [Redis Documentation](https://redis.io/docs/)
- [vsftpd Manual](https://security.appspot.com/vsftpd.html)
- [Adminer](https://www.adminer.org/)
- [Portainer Documentation](https://docs.portainer.io/)

### Tutorials
- [Docker Tutorial](docs/Tuto_Docker.pdf) — Created by kprist from 42 Belgium
- [TechWorld with Nana — Docker Tutorial for Beginners](https://www.youtube.com/watch?v=3c-iBn73dDE)
- [TechWorld with Nana — Docker Compose Tutorial](https://www.youtube.com/watch?v=SXwC9fSwct8)
- [Docker Tutorial for Beginners — Full Course in 3 Hours](https://www.youtube.com/watch?v=3c-iBn73dDE&t=8849s)
- [Learn Docker in 2026 — Complete Roadmap Beginner to Pro](https://www.youtube.com/watch?v=zFa9_K8BS8I)
- [PID 1 and Docker best practices](https://cloud.google.com/architecture/best-practices-for-building-containers#signal-handling)

### How AI Was Used


AI tools, including Claude AI and ChatGPT, were used throughout this project as learning and development assistants.

They were primarily used for:

- **Learning Docker from scratch** — Understanding core concepts such as containers, images, Dockerfiles, Docker Compose, networking, and volumes.
- **Concept clarification and system design** — Gaining a deeper understanding of how different components interact, including the overall architecture of the project and best practices for containerised environments.
- **Implementation guidance** — Assisting in writing configuration files (Dockerfiles, docker-compose.yml, scripts, and nginx.conf).
- **Multi-language support** — Helping understand and work with different technologies including Bash scripting, YAML, and service-specific configurations.
- **Service-level understanding** — Learning how each of the 8 services works (NGINX, WordPress, MariaDB, Redis, FTP, Adminer, Static Site, Portainer), how they are configured, and how they communicate within a Docker network.
- **Installation and setup** — Providing guidance on installing dependencies, configuring environments, and setting up the project inside a virtual machine.
- **Testing and debugging** — Assisting in diagnosing issues, understanding error messages, and guiding step-by-step debugging (networking issues, container communication, service failures).
- **Documentation support** — Assisting in structuring and drafting README, USER_DOC, and DEV_DOC, improving clarity, organisation, and technical accuracy.

All AI-generated suggestions were carefully reviewed, tested, and adapted. The final implementation reflects a full understanding of the system and its components.

---

## Conclusion

This project provided a comprehensive introduction to modern infrastructure design using Docker.

Through building a complete multi-service architecture from scratch, I developed a solid understanding of:

- Containerisation principles and how Docker isolates and standardises environments
- Service orchestration using Docker Compose
- Networking between containers using a custom bridge network and internal DNS
- Data persistence using Docker volumes
- Secure configuration management using Docker Secrets
- Reverse proxy architecture with NGINX and TLS termination
- The interaction between application layers (WordPress), databases (MariaDB), and caching systems (Redis)

Beyond technical knowledge, this project emphasised important engineering practices such as:

- Separation of concerns (one service per container)
- Reproducibility and automation (Dockerfiles and Makefile)
- Debugging distributed systems (networking, startup order, service dependencies)
- Writing clear and maintainable documentation

This project also reflects a real-world deployment model, where containerised applications run inside virtual machines, similar to cloud environments.

Overall, Inception helped bridge the gap between theoretical knowledge and practical system administration, providing a strong foundation for working with containerised applications in production environments.