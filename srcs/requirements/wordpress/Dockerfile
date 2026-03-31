FROM debian:bullseye

RUN apt-get update && apt-get install -y --no-install-recommends \
        php7.4-fpm \
        php7.4-mysql \
        php7.4-curl \
        php7.4-gd \
        php7.4-mbstring \
        php7.4-xml \
        php7.4-zip \
        php7.4-redis \
        wget \
        curl \
        default-mysql-client \
        ca-certificates \
        redis-tools \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

RUN wget -q -O /usr/local/bin/wp \
        https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar \
    && chmod +x /usr/local/bin/wp


RUN sed -i \
    's|listen = /run/php/php7.4-fpm.sock|listen = 9000|' \
    /etc/php/7.4/fpm/pool.d/www.conf

RUN mkdir -p /var/www/html && chown -R www-data:www-data /var/www/html

COPY tools/wp-setup.sh /wp-setup.sh
RUN chmod +x /wp-setup.sh

EXPOSE 9000

ENTRYPOINT ["/wp-setup.sh"]