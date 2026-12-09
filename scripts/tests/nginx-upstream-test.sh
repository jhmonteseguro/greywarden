#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Test for docker/nginx/default.conf: nginx follows php to a new address. A
# deploy that changes only PHP code recreates the php container (new address)
# and leaves nginx running; nginx that looked php up once at start-up then
# answers every page with 502. Runs throwaway nginx and php-fpm containers on
# their own network with fixed addresses, swaps php for a new container and
# checks nginx reaches the new one. The stack's own containers are not touched.
#
#   scripts/tests/nginx-upstream-test.sh [php-image] [nginx-image]
#   (defaults greywarden-php:8.3 and nginx:1.30-alpine; GW_TEST_SUBNET=172.31.254)
# ---------------------------------------------------------------------------
set -uo pipefail
SRC="$(cd "$(dirname "$0")/../.." && pwd)"
PHP_IMAGE=${1:-greywarden-php:8.3}
NGINX_IMAGE=${2:-nginx:1.30-alpine}
NET24=${GW_TEST_SUBNET:-172.31.254}
NAME=gw-nginx-test-$$
WORK=$(mktemp -d)

cleanup() {
    docker rm -f "$NAME-nginx" "$NAME-php-a" "$NAME-php-b" >/dev/null 2>&1
    docker network rm "$NAME" >/dev/null 2>&1
    rm -rf "$WORK"
}
trap cleanup EXIT

# One page that says which php container answered (readable by php-fpm's own user)
mkdir -p "$WORK/web"
printf '<?php echo gethostname();\n' >"$WORK/web/which.php"
chmod -R a+rX "$WORK"

docker network create --subnet "$NET24.0/24" "$NAME" >/dev/null \
    || { echo "FAIL: could not create a network on $NET24.0/24 (set GW_TEST_SUBNET to a free /24)"; exit 1; }

# php_up <a|b> <address>: a php-fpm container that answers to the name php
php_up() {
    docker run -d --name "$NAME-php-$1" --hostname "php-$1" --network "$NAME" --ip "$NET24.$2" --network-alias php \
        -v "$WORK/web:/var/www/html/web:ro" --entrypoint php-fpm "$PHP_IMAGE" -F >/dev/null
}
# answered_by <a|b>: within 15 s, a page through nginx comes from php-<a|b>
answered_by() {
    local got="" i
    for i in $(seq 1 30); do
        got=$(docker exec "$NAME-nginx" wget -qO- http://127.0.0.1/which.php 2>/dev/null) && [ "$got" = "php-$1" ] && return 0
        sleep 0.5
    done
    echo "FAIL: nginx did not reach php-$1 (last answer: '${got:-an error, e.g. 502}')"
    docker logs "$NAME-nginx" 2>&1 | grep -m3 -i error | sed 's/^/    /'
    return 1
}

FAILED=0
php_up a 10 || { echo "FAIL: could not start php-fpm from $PHP_IMAGE"; exit 1; }
docker run -d --name "$NAME-nginx" --network "$NAME" \
    -v "$SRC/docker/nginx/default.conf:/etc/nginx/conf.d/default.conf:ro" \
    -v "$WORK/web:/var/www/html/web:ro" "$NGINX_IMAGE" >/dev/null \
    || { echo "FAIL: could not start nginx from $NGINX_IMAGE"; exit 1; }
answered_by a || FAILED=1

# The deploy: php is recreated on another address, nginx keeps running
docker rm -f "$NAME-php-a" >/dev/null
php_up b 20 || { echo "FAIL: could not start the second php-fpm"; exit 1; }
answered_by b || FAILED=1

if [ "$FAILED" = 0 ]; then echo "nginx upstream test: 2 passed"; else echo "nginx upstream test: FAILED"; fi
exit "$FAILED"
