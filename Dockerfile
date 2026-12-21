FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

ARG VERSION=dev

RUN apt-get update \
 && apt-get upgrade -y \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      mlmmj postfix libsasl2-modules ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 990 mlmmj \
 && useradd --system --uid 990 --gid 990 --home-dir /var/spool/mlmmj --no-create-home --shell /usr/sbin/nologin mlmmj \
 && rm -f /etc/cron.d/mlmmj \
 && dpkg-query -W -f '${Package} ${Version}\n' > /usr/share/mlmmj-container-packages.txt

COPY bin/ /usr/local/bin/
RUN chmod 755 /usr/local/bin/* \
 && echo "$VERSION" > /usr/share/mlmmj-container-version

LABEL org.opencontainers.image.title="mlmmj container" \
      org.opencontainers.image.description="mlmmj mailing lists and newsletters behind a small Postfix, driven by mail" \
      org.opencontainers.image.source="https://github.com/motwok/mlmmj" \
      org.opencontainers.image.licenses="AGPL-3.0-only" \
      org.opencontainers.image.version="$VERSION"

VOLUME /var/spool/mlmmj
EXPOSE 25

HEALTHCHECK --interval=30s --timeout=10s --start-period=30s --retries=3 CMD ["/usr/local/bin/mlmmj-container", "health"]
ENTRYPOINT ["/usr/local/bin/mlmmj-container"]
CMD ["run"]
