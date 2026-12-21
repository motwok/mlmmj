FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends python3 python3-aiosmtpd \
 && rm -rf /var/lib/apt/lists/*

COPY mail.py /usr/local/bin/mail.py
ENTRYPOINT ["python3", "/usr/local/bin/mail.py"]
CMD ["serve"]
