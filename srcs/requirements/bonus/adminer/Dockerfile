FROM debian:bullseye

RUN apt-get update && apt-get install -y --no-install-recommends \
        php7.4-cli \
        php7.4-mysql \
        wget \
        ca-certificates \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /var/www/adminer \
    && wget -q -O /var/www/adminer/index.php \
        https://www.adminer.org/latest.php

WORKDIR /var/www/adminer

EXPOSE 8080

CMD ["php", "-S", "0.0.0.0:8080", "-t", "/var/www/adminer"]