#!/bin/bash

set -e

FTP_PASS=$(cat /run/secrets/credentials)

if ! id "${FTP_USER}" &>/dev/null; then
    echo "[FTP] Creating user '${FTP_USER}'..."
    useradd \
        -m \
        -d /var/www/html \
        -s /bin/bash \
        "${FTP_USER}"
    echo "${FTP_USER}:${FTP_PASS}" | chpasswd
fi

chown -R "${FTP_USER}:${FTP_USER}" /var/www/html 2>/dev/null || true

cat > /etc/vsftpd.conf <<EOF
# Only listen on IPv4
listen=YES
listen_ipv6=NO

anonymous_enable=NO
local_enable=YES

write_enable=YES
local_umask=022

chroot_local_user=YES
allow_writeable_chroot=YES

secure_chroot_dir=/var/run/vsftpd/empty

pasv_enable=YES
pasv_min_port=21100
pasv_max_port=21110
pasv_address=${FTP_PASV_ADDRESS}

user_sub_token=\$USER
local_root=/var/www/html
EOF

mkdir -p /var/run/vsftpd/empty

echo "[FTP] Starting vsftpd..."
exec vsftpd /etc/vsftpd.conf