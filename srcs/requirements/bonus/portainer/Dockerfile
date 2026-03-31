FROM debian:bullseye

RUN apt-get update && apt-get install -y --no-install-recommends \
        wget \
        ca-certificates \
        tar \
        openssl \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

RUN ARCH=$(dpkg --print-architecture) \
    && echo "Detected architecture: ${ARCH}" \
    && wget -q -O /tmp/portainer.tar.gz \
        "https://github.com/portainer/portainer/releases/download/2.33.5/portainer-2.33.5-linux-${ARCH}.tar.gz" \
    && tar -xzf /tmp/portainer.tar.gz -C /opt \
    && rm /tmp/portainer.tar.gz

RUN mkdir -p /certs \
    && openssl req -x509 -nodes -days 365 \
        -newkey rsa:2048 \
        -keyout /certs/portainer.key \
        -out    /certs/portainer.crt \
        -subj   "/CN=portainer.jiezhang.42.fr"

EXPOSE 9443 8000

CMD ["/opt/portainer/portainer", \
    "--tlsverify", \
    "--tlscert", "/certs/portainer.crt", \
    "--tlskey",  "/certs/portainer.key"]