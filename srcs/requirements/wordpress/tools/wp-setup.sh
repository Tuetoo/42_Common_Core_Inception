#!/bin/bash
set -e

DB_PASS=$(cat /run/secrets/db_password)
WP_ADMIN_PASS=$(cat /run/secrets/credentials)

WP_PATH="/var/www/html"

echo "[WordPress] Waiting for MariaDB to be ready..."
for i in $(seq 1 60); do
    if mysqladmin ping \
            -h mariadb \
            -u "${MYSQL_USER}" \
            -p"${DB_PASS}" \
            --silent 2>/dev/null; then
        echo "[WordPress] MariaDB is ready!"
        break
    fi
    echo "[WordPress] Attempt ${i}/60 - MariaDB not ready yet, waiting 3s..."
    sleep 3
done

if [ ! -f "${WP_PATH}/wp-config.php" ]; then
    echo "[WordPress] First run - downloading WordPress core..."

    wp core download \
        --path="${WP_PATH}" \
        --allow-root \
        --force \
        --quiet

    echo "[WordPress] Creating wp-config.php..."
    wp config create \
        --path="${WP_PATH}" \
        --dbname="${MYSQL_DATABASE}" \
        --dbuser="${MYSQL_USER}" \
        --dbpass="${DB_PASS}" \
        --dbhost=mariadb \
        --dbcharset=utf8mb4 \
        --allow-root

    echo "[WordPress] Running WordPress installer..."
    wp core install \
        --path="${WP_PATH}" \
        --url="https://${DOMAIN_NAME}" \
        --title="${WP_TITLE}" \
        --admin_user="${WP_ADMIN_USER}" \
        --admin_password="${WP_ADMIN_PASS}" \
        --admin_email="${WP_ADMIN_EMAIL}" \
        --skip-email \
        --allow-root

    echo "[WordPress] Creating editor user '${WP_USER}'..."
    wp user create \
        --path="${WP_PATH}" \
        "${WP_USER}" "${WP_USER_EMAIL}" \
        --role=editor \
        --user_pass="${WP_ADMIN_PASS}" \
        --allow-root

    echo "[WordPress] Installing Redis object cache plugin..."
    wp plugin install redis-cache \
        --activate \
        --path="${WP_PATH}" \
        --allow-root

    wp config set WP_REDIS_HOST redis \
        --path="${WP_PATH}" \
        --allow-root
    wp config set WP_REDIS_PORT 6379 \
        --raw \
        --path="${WP_PATH}" \
        --allow-root

    echo "[WordPress] Waiting for Redis..."
    for i in $(seq 1 30); do
        if redis-cli -h redis ping 2>/dev/null | grep -q PONG; then
            echo "[WordPress] Redis is ready!"
            break
        fi
        echo "[WordPress] Redis not ready, retring..."
        sleep 2
    done
    
    
    wp redis enable \
        --path="${WP_PATH}" \
        --allow-root

    echo "[WordPress] First-run setup complete."
fi


echo "[WordPress] Fixing file ownership..."
chown -R www-data:www-data "${WP_PATH}"


echo "[WordPress] Ensuring /run/php exists..."
mkdir -p /run/php
chown www-data:www-data /run/php


echo "[WordPress] Starting PHP-FPM on port 9000..."
exec php-fpm7.4 -F -R