# Unit test environment: kcov for line coverage of the shell scripts, PHP for the web entry point.
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends kcov php8.4-cli python3 \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 990 mlmmj \
 && useradd --system --uid 990 --gid 990 --no-create-home --shell /usr/sbin/nologin mlmmj
