FROM debian:bullseye

RUN apt-get update && apt-get install -y --no-install-recommends \
        nginx \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY html/ /var/www/static/

RUN chown -R www-data:www-data /var/www/static \
    && chmod -R 755 /var/www/static

RUN printf 'server {\n\
    listen 9090;\n\
    root /var/www/static;\n\
    index index.html;\n\
    location / { try_files $uri $uri/ =404; }\n\
}\n' > /etc/nginx/sites-available/default

CMD ["nginx", "-g", "daemon off;"]