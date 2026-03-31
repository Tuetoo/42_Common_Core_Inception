FROM debian:bullseye

RUN apt-get update && apt-get install -y --no-install-recommends \
        vsftpd \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY tools/ftp-setup.sh /ftp-setup.sh
RUN chmod +x /ftp-setup.sh

EXPOSE 21
EXPOSE 21100-21110

ENTRYPOINT ["/ftp-setup.sh"]