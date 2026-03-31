FROM debian:bullseye
RUN apt-get update && apt-get install -y --no-install-recommends mariadb-server \
    && apt-get clean && rm -rf /var/lib/apt/lists/*
RUN mkdir -p /var/run/mysqld && chown -R mysql:mysql /var/run/mysqld
COPY ./tools/init-db.sh /init-db.sh
RUN chmod +x /init-db.sh

EXPOSE 3306

ENTRYPOINT ["/init-db.sh"]