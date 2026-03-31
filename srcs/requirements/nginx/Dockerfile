FROM debian:bullseye

RUN apt-get update && apt-get install -y --no-install-recommends \
        nginx \
        openssl \
        curl \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

ARG BUILD_LOGIN=jiezhang
RUN openssl req -x509 -nodes -days 365 \
        -newkey rsa:2048 \
        -keyout /etc/ssl/private/nginx-selfsigned.key \
        -out    /etc/ssl/certs/nginx-selfsigned.crt \
        -subj   "/C=FR/ST=IleDeFrance/L=Paris/O=42School/OU=jiezhang/CN=${BUILD_LOGIN}.42.fr"

COPY conf/nginx.conf /etc/nginx/sites-available/default

RUN ln -sf /etc/nginx/sites-available/default /etc/nginx/sites-enabled/default \
    && rm -f /etc/nginx/sites-enabled/default.bak

EXPOSE 443

CMD ["nginx", "-g", "daemon off;"]