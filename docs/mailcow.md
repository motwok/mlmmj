# Using the container with mailcow

The container knows nothing about mailcow. mailcow delivers mail for the list addresses to it, and it
sends everything back through mailcow, which signs it with DKIM. No list domain of its own is needed:
the lists use addresses of a domain mailcow already serves.

> **Status:** these steps follow mailcow's documented features but have not yet been tested end to end
> on a live mailcow. Please report what you find.

```mermaid
flowchart LR
  I[Internet] --> P[mailcow Postfix]
  P -- "news@example.org<br/>transport map" --> M[mlmmj container :25]
  M -- "SMTP AUTH :587" --> P
  P -- "DKIM signed" --> O[Readers]
```

## 1. Put the container into mailcow's network

In mailcow's `docker-compose.override.yml`, or in a compose project of its own that joins the network:

```yaml
services:
  mlmmj:
    image: ghcr.io/motwok/mlmmj:latest
    restart: unless-stopped
    environment:
      MLMMJ_RELAYHOST: "[postfix-mailcow]:587"
      MLMMJ_RELAY_USER: newsletter@example.org
      MLMMJ_RELAY_PASSWORD_FILE: /run/secrets/relay_password
      MLMMJ_RELAY_TLS: encrypt
      MLMMJ_HOSTNAME: mail.example.org
    secrets:
      - relay_password
    volumes:
      - lists:/var/spool/mlmmj
      - queue:/var/spool/postfix
    networks:
      mailcow:
        aliases:
          - mlmmj

  # Optional web interface, see configuration.md.
  mlmmj-web:
    image: ghcr.io/motwok/mlmmj-web:latest
    restart: unless-stopped
    environment:
      MLMMJ_WEB_USER: admin
      MLMMJ_WEB_PASSWORD_FILE: /run/secrets/web_password
    secrets:
      - web_password
    volumes:
      - lists:/var/spool/mlmmj
    ports:
      - "127.0.0.1:8080:8080"

networks:
  mailcow:
    external: true
    name: mailcowdockerized_mailcow-network

secrets:
  relay_password:
    file: ./relay_password
  web_password:
    file: ./web_password

volumes:
  lists:
  queue:
```

`MLMMJ_RELAY_TLS: encrypt` encrypts without checking the certificate name, because the certificate of
mailcow is issued for its public name, not for `postfix-mailcow`.

To make sure only mailcow delivers to the container, set `MLMMJ_ALLOWED_CLIENTS` to the subnet of
mailcow's network (`IPV4_NETWORK` in `mailcow.conf`, e.g. `172.22.1.0/24`).

## 2. Outgoing: a mailbox for sending

1. Create a mailbox, e.g. `newsletter@example.org`, and put its password into `relay_password`.
2. Allow it to send as the list address: in the mailbox settings add `news@example.org` to the
   addresses it may send as. mlmmj uses envelope senders like `news+bounces-...@example.org`.
3. mlmmj sends one message per reader. Raise the rate limit of that mailbox so mailcow does not
   throttle an issue.

## 3. Incoming: route the list address to the container

1. In mailcow add a **transport map** with destination `news@example.org` and next hop
   `[mlmmj]:25`. Because of the recipient delimiter `+`, the entry also covers `news+subscribe@`,
   `news+unsubscribe@` and the confirmation addresses.
2. mailcow only accepts mail for addresses it knows, and an alias that points to a mailbox would be
   rewritten to that mailbox before the transport map applies. How to make mailcow accept the list
   address without rewriting it is the open point of the status note above.

## 4. Create the newsletter

```sh
docker exec mlmmj mlmmj-container create news@example.org you@example.org de
```

Send a mail to `news+subscribe@example.org` from another address and follow the confirmation to check
the whole path.

## DMARC

Issues are sent with the owner's `From:` through mailcow, so they are signed for your own domain and
pass DMARC. Keep the owner address in a domain mailcow signs.
