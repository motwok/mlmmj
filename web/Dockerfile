FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

ARG VERSION=dev

RUN apt-get update \
 && apt-get upgrade -y \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      mlmmj-php-web-admin apache2-bin libapache2-mod-php8.4 php8.4-cli \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 990 mlmmj \
 && useradd --system --uid 990 --gid 990 --home-dir /var/spool/mlmmj --no-create-home --shell /usr/sbin/nologin mlmmj \
 && rm -f /etc/cron.d/mlmmj \
 && dpkg-query -W -f '${Package} ${Version}\n' > /usr/share/mlmmj-web-packages.txt

COPY web/tunables.pl /etc/mlmmj-php-web-admin/tunables.pl
COPY web/httpd.conf /etc/mlmmj-web/httpd.conf
COPY web/mlmmj-web /usr/local/bin/mlmmj-web
RUN chmod 755 /usr/local/bin/mlmmj-web \
 && echo "$VERSION" > /usr/share/mlmmj-web-version

LABEL org.opencontainers.image.title="mlmmj container web interface" \
      org.opencontainers.image.description="Web interface for the lists of the mlmmj container" \
      org.opencontainers.image.source="https://github.com/motwok/mlmmj" \
      org.opencontainers.image.licenses="AGPL-3.0-only" \
      org.opencontainers.image.version="$VERSION"

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=10s --start-period=15s --retries=3 CMD ["/usr/local/bin/mlmmj-web", "health"]
ENTRYPOINT ["/usr/local/bin/mlmmj-web"]
CMD ["run"]
