#!/bin/sh
# Smoke test: a newsletter driven by mail, end to end, against an SMTP sink as relay host, and the
# web interface on the same volume.
# Usage: IMAGE=mlmmj:test WEB_IMAGE=mlmmj-web:test sh tests/smoke/run.sh
set -eu
cd "$(dirname "$0")"

IMAGE=${IMAGE:-mlmmj:test}
WEB_IMAGE=${WEB_IMAGE:-mlmmj-web:test}
P=mlmmj-smoke-$$
NET=$P-net
VOL=$P-lists
WEB=http://web:8080
WEB_USER="admin"
WEB_PASSWORD=smoke-secret
LIST=news@example.org
OWNER=owner@example.org
ALICE=alice@example.net
MALLORY=mallory@example.net

cleanup() {
    status=$?
    if [ "$status" -ne 0 ]; then
        echo "--- mlmmj log"
        docker logs "$P-mlmmj" 2>&1 | tail -n 80 || true
        echo "--- web log"
        docker logs "$P-web" 2>&1 | tail -n 40 || true
        echo "--- sink"
        docker exec "$P-sink" sh -c 'for f in /sink/*.eml; do echo "== $f"; head -n 40 "$f"; done' 2>/dev/null || true
    fi
    docker rm -f "$P-mlmmj" "$P-sink" "$P-web" > /dev/null 2>&1 || true
    docker network rm "$NET" > /dev/null 2>&1 || true
    docker volume rm "$VOL" > /dev/null 2>&1 || true
    exit "$status"
}
trap cleanup EXIT INT TERM

mail() {
    docker exec "$P-sink" python3 /usr/local/bin/mail.py "$@"
}

web() {
    mail "$1" "$WEB" "$WEB_USER" "$WEB_PASSWORD" "$LIST" "$2" "$3"
}

step() {
    echo "* $1"
}

wait_healthy() {
    for _ in $(seq 30); do
        docker exec "$1" "$2" health && return
        sleep 1
    done
    docker exec "$1" "$2" health
}

docker build -q -t "$P-sink" -f sink.Dockerfile . > /dev/null
docker network create "$NET" > /dev/null
docker run -d --name "$P-sink" --network "$NET" --network-alias sink "$P-sink" > /dev/null
docker run -d --name "$P-mlmmj" --network "$NET" --network-alias lists -v "$VOL:/var/spool/mlmmj" \
    -e MLMMJ_RELAYHOST='[sink]:25' -e MLMMJ_HOSTNAME=lists.example.org -e MLMMJ_INET_PROTOCOLS=ipv4 \
    "$IMAGE" > /dev/null
docker create --name "$P-web" --network "$NET" --network-alias web -v "$VOL:/var/spool/mlmmj" \
    -e MLMMJ_WEB_USER="$WEB_USER" -e MLMMJ_WEB_PASSWORD_FILE=/run/web_password "$WEB_IMAGE" > /dev/null
docker cp web_password "$P-web:/run/web_password"
docker start "$P-web" > /dev/null

step "no relay host, no start"
docker run --rm "$IMAGE" 2>&1 | grep -q "MLMMJ_RELAYHOST is not set"

step "web interface: no user, no start"
docker run --rm "$WEB_IMAGE" 2>&1 | grep -q "MLMMJ_WEB_USER is not set"

step "containers become healthy"
wait_healthy "$P-mlmmj" mlmmj-container
wait_healthy "$P-web" mlmmj-web

step "create a newsletter"
docker exec "$P-mlmmj" mlmmj-container create "$LIST" "$OWNER"
docker exec "$P-mlmmj" mlmmj-container lists | grep -qx "$LIST 0"
if docker exec "$P-mlmmj" mlmmj-container create "$LIST" "$OWNER" 2> /dev/null; then
    echo "creating a list twice must fail"; exit 1
fi

step "unknown recipient is rejected"
mail send lists "$ALICE" other@example.org "hello" 2>&1 | grep -q SMTPRecipientsRefused

step "subscribe by mail with confirmation"
mail send lists bounce-alice@example.net news+subscribe@example.org "subscribe" "x" "Alice <$ALICE>" "Secretary <secretary@example.net>"
confirm=$(mail find "$ALICE" 'news\+confsub-[0-9a-zA-Z]+@example\.org')
mail send lists "$ALICE" "$confirm" "confirm"
for _ in $(seq 30); do
    docker exec "$P-mlmmj" mlmmj-container lists | grep -qx "$LIST 1" && break
    sleep 1
done
docker exec "$P-mlmmj" mlmmj-container lists | grep -qx "$LIST 1"

step "subscription log: request and confirmation with SMTP sender, Sender and From"
log=$(docker exec "$P-mlmmj" mlmmj-container log "$LIST")
echo "$log" | grep '"event":"subscribe-request","result":"confirmation-sent","address":"alice@example.net","smtp_sender":"bounce-alice@example.net","mime_sender":"Secretary <secretary@example.net>","from":"Alice <alice@example.net>","message_id":"<' > /dev/null
echo "$log" | grep '"event":"subscribe-confirm","result":"subscribed","address":"alice@example.net","smtp_sender":"alice@example.net","mime_sender":"","from":"alice@example.net"' > /dev/null
mail send lists "$MALLORY" news+confsub-0000000000000000@example.org "guess"
docker exec "$P-mlmmj" mlmmj-container log "$LIST" | grep '"event":"subscribe-confirm","result":"unknown-cookie","address":"","smtp_sender":"mallory@example.net"' > /dev/null

step "web interface: login required"
mail http "$WEB/" | head -n 1 | grep -qx 401
mail http "$WEB/" "$WEB_USER" wrong | head -n 1 | grep -qx 401
mail http "$WEB/" "$WEB_USER" "$WEB_PASSWORD" | grep -q 'edit.php?list=news%40example.org'

step "web interface: settings page without the double opt-in switch"
page=$(mail http "$WEB/edit.php?list=news%40example.org" "$WEB_USER" "$WEB_PASSWORD")
echo "$page" | head -n 1 | grep -qx 200
echo "$page" | grep -q 'name="prefix"'
if echo "$page" | grep -q 'nosubconfirm\|name="listaddress"\|name="relayhost"'; then
    echo "settings page offers a setting it must not"; exit 1
fi

step "web interface: change settings, keep the others"
web setting prefix "[News]"
web setting delheaders "Reply-To:"
web setting customheaders 'List-Id: <news.example.org>\nList-Unsubscribe: <mailto:news+unsubscribe@example.org>\nPrecedence: list\nReply-To: newsletter@example.org'
d=/var/spool/mlmmj/news@example.org/control
docker exec "$P-mlmmj" grep -qx '\[News\]' "$d/prefix"
docker exec "$P-mlmmj" test -f "$d/modonlypost"
docker exec "$P-mlmmj" test -f "$d/moderated"
docker exec "$P-mlmmj" grep -qx "$OWNER" "$d/moderators"
docker exec "$P-mlmmj" grep -qx "$LIST" "$d/listaddress"

step "the owner's post waits for the owner's release"
mail send lists "$OWNER" "$LIST" "Newsletter 1" "first issue"
release=$(mail find "$OWNER" 'news\+release-[0-9a-zA-Z]+@example\.org')
[ "$(mail count "$ALICE" 'Subject: Newsletter 1')" = 0 ]
mail send lists "$OWNER" "$release" "release"
mail find "$ALICE" 'Subject: \[News\] Newsletter 1' > /dev/null
mail find "$ALICE" 'List-Unsubscribe: <mailto:news\+unsubscribe@example\.org>' > /dev/null
mail find "$ALICE" 'Reply-To: newsletter@example\.org' > /dev/null

step "a post from anyone else is dropped"
mail send lists "$MALLORY" "$LIST" "Spam" "buy now"
sleep 5
[ "$(mail count "$ALICE" 'Subject: Spam')" = 0 ]
[ "$(mail count "$OWNER" 'Spam')" = 0 ]

step "unsubscribe by mail with confirmation"
mail send lists "$ALICE" news+unsubscribe@example.org "unsubscribe"
confirm=$(mail find "$ALICE" 'news\+confunsub-[0-9a-zA-Z]+@example\.org')
mail send lists "$ALICE" "$confirm" "confirm"
for _ in $(seq 30); do
    docker exec "$P-mlmmj" mlmmj-container lists | grep -qx "$LIST 0" && break
    sleep 1
done
docker exec "$P-mlmmj" mlmmj-container lists | grep -qx "$LIST 0"

docker exec "$P-mlmmj" mlmmj-container log "$LIST" | grep '"event":"unsubscribe-request","result":"confirmation-sent","address":"alice@example.net"' > /dev/null
docker exec "$P-mlmmj" mlmmj-container log "$LIST" | grep '"event":"unsubscribe-confirm","result":"not-subscribed","address":"alice@example.net"' > /dev/null

step "web interface: add and remove a subscriber"
web subscribers add bob@example.net
docker exec "$P-mlmmj" mlmmj-container lists | grep -qx "$LIST 1"
mail http "$WEB/subscribers.php?list=news%40example.org" "$WEB_USER" "$WEB_PASSWORD" | grep -q 'bob@example.net'
web subscribers remove bob@example.net
docker exec "$P-mlmmj" mlmmj-container lists | grep -qx "$LIST 0"

step "lists survive a new container"
docker rm -f "$P-mlmmj" > /dev/null
docker run -d --name "$P-mlmmj" --network "$NET" --network-alias lists -v "$VOL:/var/spool/mlmmj" \
    -e MLMMJ_RELAYHOST='[sink]:25' -e MLMMJ_HOSTNAME=lists.example.org -e MLMMJ_INET_PROTOCOLS=ipv4 \
    "$IMAGE" > /dev/null
wait_healthy "$P-mlmmj" mlmmj-container
docker exec "$P-mlmmj" mlmmj-container lists | grep -qx "$LIST 0"
[ "$(docker exec "$P-mlmmj" mlmmj-container log "$LIST" | wc -l)" = 5 ]

echo "smoke test passed"
