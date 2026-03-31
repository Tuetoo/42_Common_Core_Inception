#!/bin/bash

set -e
DB_PASS=$(cat /run/secrets/db_password)
DB_ROOT_PASS=$(cat /run/secrets/db_root_password)

if [ ! -d "/var/lib/mysql/mysql" ]; then
    echo "[MariaDB] Fresh data directory - initialising..."
    mysql_install_db --user=mysql --datadir=/var/lib/mysql > /dev/null
    echo "[MariaDB] Data directory initialised."
fi

echo "[MariaDB] Starting temporary instance for configuration..."
mysqld --user=mysql \
       --skip-networking \
       --socket=/var/run/mysqld/mysqld.sock \
       --pid-file=/var/run/mysqld/mysqld-temp.pid &
TEMP_PID=$!

echo "[MariaDB] Waiting for temporary instance..."
for i in $(seq 1 30); do
    if mysqladmin ping --socket=/var/run/mysqld/mysqld.sock --silent 2>/dev/null; then
        echo "[MariaDB] Temporary instance ready (attempt ${i})."
        break
    fi
    sleep 1
done

echo "[MariaDB] Configuring root password, database, and application user..."
mysql --socket=/var/run/mysqld/mysqld.sock -u root << EOSQL
-- Set root password the reliable way for MariaDB 10.4+
SET PASSWORD FOR 'root'@'localhost' = PASSWORD('${DB_ROOT_PASS}');
 
-- Create application database
CREATE DATABASE IF NOT EXISTS \`${MYSQL_DATABASE}\`;
 
-- Create application user (% = any host inside the Docker network)
CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON \`${MYSQL_DATABASE}\`.* TO '${MYSQL_USER}'@'%';
 
FLUSH PRIVILEGES;
EOSQL

echo "[MariaDB] SQL configuration complete."

echo "[MariaDB] Shutting down temporary instance..."
mysqladmin --socket=/var/run/mysqld/mysqld.sock \
           -u root \
           -p"${DB_ROOT_PASS}" \
           shutdown 2>/dev/null || kill "$TEMP_PID"
wait "$TEMP_PID" 2>/dev/null || true
sleep 1

echo "[MariaDB] Starting MariaDB server..."
exec mysqld --user=mysql --bind-address=0.0.0.0