# USER_DOC — Inception Project User Documentation

This document explains how an end user or administrator can operate the Inception infrastructure: understanding what services are available, how to start and stop the stack, how to access each service, how to manage credentials, and how to verify that everything is running correctly.

---

## Table of Contents

1. [What Services Are Provided?](#what-services-are-provided)
2. [Starting and Stopping the Stack](#starting-and-stopping-the-stack)
3. [Accessing the Services](#accessing-the-services)
4. [Managing Credentials](#managing-credentials)
5. [Checking That Services Are Running](#checking-that-services-are-running)
6. [Common Operations](#common-operations)
7. [Troubleshooting](#troubleshooting)

---

## What Services Are Provided?

The Inception stack runs **8 services**, each isolated in its own Docker container. Here is a summary of what each one does:

| Service | What it does | How you access it |
|---|---|---|
| **NGINX** | Reverse proxy, handles all HTTPS traffic and TLS encryption | Entry point for all browser access (port 443 only) |
| **WordPress** | The main website and content management system (CMS) | `https://jiezhang.42.fr/` |
| **MariaDB** | The database that stores all WordPress content | Internal only (via Adminer or WordPress) |
| **Redis** | In-memory cache for WordPress — speeds up the site | Internal only (transparent to users) |
| **FTP** | File Transfer Protocol server for the WordPress files | FTP client on port 21 |
| **Static Site** | A simple HTML showcase page | `https://jiezhang.42.fr/static/` |
| **Adminer** | Web-based database administration tool | `https://jiezhang.42.fr/adminer/` |
| **Portainer** | Web-based Docker container management dashboard | `https://jiezhang.42.fr/portainer/` |

**Important about port access:**
- **Port 443 is the only web port exposed to the outside world.** All web services (WordPress, Adminer, Static Site, Portainer) are accessible through a single HTTPS connection on port 443, routed by URL path. There are no separate port numbers for different web services.
- **FTP** is the only exception — it uses ports 21 and 21100-21110 because FTP is a separate protocol that cannot run over HTTPS.

**Browser security warning:** NGINX uses a **self-signed TLS certificate**. Your browser will show a security warning on first visit. This is expected — click "Advanced" and then "Proceed" (or the equivalent in your browser) to continue.

---

## Starting and Stopping the Stack

All management commands are run from the **root of the repository** (the directory containing the `Makefile`).

### Starting the stack

```bash
make
```

This command:
1. Creates the data directories on the host (`/home/jiezhang/data/wordpress`, `/home/jiezhang/data/mariadb`, `/home/jiezhang/data/static`)
2. Builds all Docker images from their Dockerfiles
3. Starts all 8 containers in the correct order
4. Prints the URLs to access each service

**First-run note:** The first time you run `make`, WordPress is fully installed automatically. This may take 1–2 minutes. MariaDB initialises the database and WordPress downloads its core files, installs plugins, and creates both user accounts.

### Stopping the stack (data preserved)

```bash
make stop
```

Stops all running containers. All data (database content, WordPress files) is preserved. You can restart with `make start`.

### Restarting stopped containers

```bash
make start
```

Restarts containers that were stopped with `make stop`. All your data is intact.

### Removing containers (data preserved)

```bash
make down
```

Stops and removes the containers and the Docker network. **Data is preserved** in the host directories (`/home/jiezhang/data/`). Run `make` again to rebuild and restart.

### Full rebuild (keeps data)

```bash
make re
```

Equivalent to `make down` then `make`. Removes containers and rebuilds them from scratch. Data is preserved.

### Complete cleanup (destroys all data)

```bash
make fclean
```

**Warning: this deletes all data.** Removes all containers, images, volumes, and the host data directories. After this, the next `make` will start completely fresh — a new empty WordPress installation.

---

## Accessing the Services

All web services are accessed through **a single port: 443**. You do not need to remember different port numbers for different services — everything is under the same `https://jiezhang.42.fr/` domain, separated by URL path.

### WordPress Website

**URL:** `https://jiezhang.42.fr/`

The main public-facing website. Visitors can read posts and pages.

**To log into the admin panel:**
- URL: `https://jiezhang.42.fr/wp-admin`
- Username: `jiezhang` (the admin account — does not contain "admin")
- Password: the value in `secrets/credentials.txt`

From the admin panel you can create and edit posts, install plugins, manage users, change the site theme, and configure settings.

**The second WordPress user (editor role):**
- Username: `editor42`
- Password: same as admin (from `secrets/credentials.txt`)
- Role: Editor — can create and edit posts but cannot access admin settings

---

### Adminer — Database Administration

**URL:** `https://jiezhang.42.fr/adminer/`

> Note the trailing slash — it is required for correct routing.

Adminer provides a visual interface to browse and query the WordPress database.

**Login credentials:**
- System: MySQL
- Server: `mariadb`
- Username: the value of `MYSQL_USER` in `srcs/.env` (default: `wpuser`)
- Password: the value in `secrets/db_password.txt`
- Database: the value of `MYSQL_DATABASE` in `srcs/.env` (default: `wordpress`)

From Adminer you can view all WordPress tables, run SQL queries, export the database, and inspect stored data.

---

### Static Showcase Site

**URL:** `https://jiezhang.42.fr/static/`

A simple, static HTML page showing the project overview and technology stack. No login required.

---

### Portainer — Container Management

**URL:** `https://jiezhang.42.fr/portainer/`

> Note the trailing slash — it is required for correct routing.

Portainer provides a graphical dashboard for monitoring all Docker containers.

**First-time setup:** On first access, Portainer asks you to create an admin account (username and password of your choice). After logging in, click "Get Started" and select the "local" Docker environment to see all containers.

From Portainer you can:
- See the status (running/stopped) of all 8 containers
- View real-time CPU, memory, and network usage
- Read container logs directly in the browser
- Start, stop, or restart individual containers
- Inspect volumes and networks

---

### FTP Server

FTP uses its own protocol and dedicated ports — it is the only service not accessible through port 443.

**Connection details:**
- Host: `jiezhang.42.fr` (or the VM's IP address)
- Port: `21`
- Protocol: FTP (plain, not FTPS — the FTP container uses vsftpd in plain mode)
- Username: the value of `FTP_USER` in `srcs/.env` (default: `ftpuser`)
- Password: the value in `secrets/credentials.txt`
- Mode: **Passive** (required — use passive mode in your FTP client)

The FTP user lands directly in `/var/www/html` (the WordPress root directory) and is confined there (chroot jail — cannot navigate to other directories on the server).

**Recommended FTP client:** FileZilla or CyberDuck (both free, cross-platform). Set Transfer Mode to Passive.

---

## Managing Credentials

All credentials are stored in two locations, both of which are **gitignored** and never committed to the repository.

### Secret Files (passwords)

Located in `secrets/` at the repository root:

| File | Contents | Used by |
|---|---|---|
| `secrets/credentials.txt` | WordPress admin password + FTP user password | WordPress setup, FTP server |
| `secrets/db_password.txt` | MariaDB application user password | WordPress ↔ MariaDB, Adminer login |
| `secrets/db_root_password.txt` | MariaDB root password | MariaDB initialisation only |

**To change a password:**
1. Edit the corresponding file in `secrets/`
2. Run `make fclean` to remove all containers and data
3. Run `make` to rebuild everything with the new password

**Important:** Changing passwords after the WordPress database is already initialised requires a full rebuild (`make fclean && make`), because the old passwords are stored inside the database.

### Environment Variables (non-sensitive configuration)

Located in `srcs/.env`:

| Variable | Default value | Purpose |
|---|---|---|
| `DOMAIN_NAME` | `jiezhang.42.fr` | WordPress site URL, NGINX server name |
| `MYSQL_DATABASE` | `wordpress` | Database name |
| `MYSQL_USER` | `wpuser` | Database application username |
| `WP_TITLE` | `Inception by jiezhang` | WordPress site title |
| `WP_ADMIN_USER` | `jiezhang` | WordPress admin username |
| `WP_ADMIN_EMAIL` | `jiezhang@student.42.fr` | WordPress admin email |
| `WP_USER` | `editor42` | WordPress editor username |
| `WP_USER_EMAIL` | `editor@student.42.fr` | WordPress editor email |
| `FTP_USER` | `ftpuser` | FTP username |
| `FTP_PASV_ADDRESS` | `192.168.64.3` | FTP passive address (set to VM IP for external FTP access) |

---

## Checking That Services Are Running

### Quick status check

```bash
make ps
```

This shows all containers, their status (Up/Exited), and their port bindings. All 8 containers should show `Up`.

Expected output — note that **only NGINX shows a host-facing port (443)**:

```
NAME           IMAGE        STATUS             PORTS
nginx          nginx        Up                 0.0.0.0:443->443/tcp
wordpress      wordpress    Up                 9000/tcp
mariadb        mariadb      Up (healthy)       3306/tcp
redis          redis        Up                 6379/tcp
ftp            ftp          Up                 0.0.0.0:21->21/tcp, 0.0.0.0:21100-21110->21100-21110/tcp
static-site    static-site  Up
adminer        adminer      Up                 8080/tcp
portainer      portainer    Up                 9443/tcp
```

### Verify all web services are accessible through port 443

```bash
# WordPress
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/
# Expected: 200 or 301

# Adminer
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/adminer/
# Expected: 200

# Static site
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/static/
# Expected: 200

# Portainer
curl -k -o /dev/null -w "%{http_code}" https://jiezhang.42.fr/portainer/
# Expected: 200 or 302
```

### Verify port 80 (HTTP) is not accessible

```bash
curl http://jiezhang.42.fr
# Expected: connection refused or no response — HTTP is not exposed
```

### View logs for a specific service

```bash
make logs s=nginx       # NGINX logs
make logs s=wordpress   # WordPress + PHP-FPM logs
make logs s=mariadb     # MariaDB logs
make logs               # All logs combined
```

### Verify HTTPS is working

```bash
curl -k https://jiezhang.42.fr/
```

The `-k` flag ignores the self-signed certificate warning. You should see WordPress HTML output.

### Verify MariaDB healthcheck

```bash
docker inspect mariadb | grep -A 5 '"Health"'
```

The status should show `"Status": "healthy"`.

### Verify Redis is responding

```bash
docker exec redis redis-cli ping
```

Should return `PONG`.

### Verify WordPress Redis cache is active

```bash
docker exec wordpress wp redis status --allow-root --path=/var/www/html
```

Should show `Status: Connected`.

### Verify volumes exist and point to the correct host path

```bash
docker volume ls
docker volume inspect inception_wordpress
docker volume inspect inception_mariadb
```

The `inspect` output should show `"device": "/home/jiezhang/data/wordpress"` (or `mariadb`).

### Verify TLS version

```bash
openssl s_client -connect jiezhang.42.fr:443 -tls1_3 2>&1 | grep "Protocol"
# Expected: Protocol: TLSv1.3
```

---

## Common Operations

### Create a new WordPress post (as admin)

1. Go to `https://jiezhang.42.fr/wp-admin`
2. Log in with admin credentials
3. Click "Posts" → "Add New"
4. Write your post and click "Publish"
5. Visit `https://jiezhang.42.fr/` to see the post live

### Add a comment (as editor or visitor)

1. Visit `https://jiezhang.42.fr/`
2. Click on a post
3. Scroll to the bottom and fill in the comment form
4. Submit the comment

### Export the database

1. Open Adminer at `https://jiezhang.42.fr/adminer/`
2. Log in (see credentials above)
3. Select the `wordpress` database
4. Click "Export" → choose SQL format → "Export"

### Download or upload files via FTP

1. Open FileZilla or CyberDuck
2. Connect: Host `jiezhang.42.fr`, Port `21`, Protocol FTP, Encryption "Use plain FTP", Transfer Mode Passive
3. Username and password from `FTP_USER` and `secrets/credentials.txt`
4. You will be inside `/var/www/html` — this is the WordPress root

### Restart a single container

```bash
docker restart nginx        # Restart only NGINX
docker restart wordpress    # Restart only WordPress
docker restart mariadb      # Restart only MariaDB
```

---

## Troubleshooting

### Browser shows "Connection refused" on port 443

1. Check that all containers are running: `make ps`
2. Check NGINX logs: `make logs s=nginx`
3. Make sure the domain is in `/etc/hosts`: `grep jiezhang /etc/hosts`
4. If missing: `make setup-hosts`

### "404 Not Found" when accessing `/adminer/` or `/portainer/`

The trailing slash is required. Ensure you are visiting:
- `https://jiezhang.42.fr/adminer/` (with trailing slash)
- `https://jiezhang.42.fr/portainer/` (with trailing slash)

### WordPress shows the installation page

This means WordPress was not set up correctly on first run.

1. Check WordPress logs: `make logs s=wordpress`
2. Check if MariaDB was healthy when WordPress started: `make logs s=mariadb`
3. Full reset: `make fclean && make`

### MariaDB container keeps restarting

1. Check MariaDB logs: `make logs s=mariadb`
2. Make sure the data directory exists: `ls /home/jiezhang/data/mariadb`
3. If the data directory is corrupted: `make fclean && make`

### "502 Bad Gateway" from NGINX

This means NGINX cannot reach PHP-FPM in the WordPress container.

1. Check WordPress status: `docker inspect wordpress`
2. Check if PHP-FPM is listening: `docker exec wordpress ps aux | grep php`
3. Check if WordPress `depends_on` MariaDB healthcheck passed: `make logs s=wordpress`

### FTP connection refused or timeout

1. Confirm the FTP container is running: `make ps`
2. Check FTP logs: `make logs s=ftp`
3. Make sure your FTP client is using **passive mode**
4. If connecting from outside the VM, ensure `FTP_PASV_ADDRESS` in `.env` is set to the VM's actual IP, then run `make re`

### Portainer shows no containers or blank page

1. Open Portainer: `https://jiezhang.42.fr/portainer/`
2. If it shows "No local environment found": click "Environments" → "Add environment" → "Docker Standalone" → "Socket" → connect
3. If the page is blank, it may be a WebSocket issue — try a different browser or disable browser extensions
4. Restart if needed: `docker restart portainer`