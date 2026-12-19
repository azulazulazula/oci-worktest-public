#!/usr/bin/env bash
set -euo pipefail

[[ $(id -u) == 0 ]]
sha256sum --check drupal-image.sha256
pg_isready -h 127.0.0.1 -p 5432 -d drupal
db_ready=$(runuser -u postgres -- psql -X -At -v ON_ERROR_STOP=1 -d drupal -c "
  SELECT pg_get_userbyid(datdba) = 'drupal_app'
     AND EXISTS (SELECT FROM pg_extension WHERE extname = 'pg_trgm')
  FROM pg_database WHERE datname = current_database();
")
[[ "$db_ready" == t ]]

bash install.sh docker.io
systemctl enable --now docker
docker load --input drupal-image.tar.gz

image=drupal-gcp:11.5.1
if docker container inspect drupal-test >/dev/null 2>&1; then
  [[ $(docker container inspect --format '{{.Image}}' drupal-test) == "$(docker image inspect --format '{{.Id}}' "$image")" ]]
  if [[ $(docker container inspect --format '{{.State.Running}}' drupal-test) == false ]]; then
    docker start drupal-test
  fi
else
  docker run --detach --name drupal-test --restart unless-stopped --network host \
    --memory 512m --log-opt max-size=10m --log-opt max-file=2 \
    --mount type=volume,src=drupal-sites,dst=/opt/drupal/web/sites "$image"
fi

docker exec drupal-test php -r '
  $connection = fsockopen("127.0.0.1", 5432, $code, $message, 5);
  if (!$connection || !extension_loaded("pdo_pgsql")) {
    exit(1);
  }
'
curl --fail --silent --show-error --retry 10 --retry-connrefused \
  --output /dev/null http://127.0.0.1:8081/core/install.php

config=/etc/nginx/conf.d/drupal-test.conf
if [[ -e "$config" ]]; then
  cmp nginx.conf "$config"
else
  install -m 0644 nginx.conf "$config"
  if ! nginx -t || ! systemctl reload nginx; then
    rm -f -- "$config"
    nginx -t && systemctl reload nginx
    exit 1
  fi
fi

status=$(curl --fail --silent --show-error --output /dev/null \
  --write-out '%{http_code}' http://127.0.0.1/core/install.php)
[[ "$status" == 200 ]]
printf 'Nginx -> Drupal installer: HTTP %s\n' "$status"
