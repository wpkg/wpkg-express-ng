#!/bin/sh
# Run with: sh tests/php-compat-smoke.sh [php:7.4.3-cli|php:5.6-cli]
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
image=${1:-php:7.4.3-cli}

docker run --rm -i --network none \
    --mount "type=bind,src=$root,dst=/source,readonly" \
    "$image" sh -eu -c '
        mkdir -p /tmp/wpkg/config /tmp/wpkg/tmp/cache/models /tmp/wpkg/tmp/cache/persistent /tmp/wpkg/tmp/logs
        cd /tmp/wpkg
        cp -R /source/cake /source/controllers /source/models /source/views /source/webroot .
        cp /source/*.php .
        cp /source/config/bootstrap.php /source/config/core.php /source/config/inflections.php /source/config/routes.php config/

        php -r "echo \"Testing PHP \", PHP_VERSION, PHP_EOL;"
        cat > /tmp/request.php
        status=0
        php -d date.timezone=UTC -d display_errors=0 -d log_errors=1 -d error_log=/dev/stderr \
            -f /tmp/request.php > /tmp/response 2> /tmp/php.log || status=$?
        if [ "$status" -ne 0 ] || ! grep -Fq "<legend>Step 1 of 2" /tmp/response || \
            ! grep -Fq "name=\"data[Installer][database]\"" /tmp/response; then
            printf "Installer smoke test failed (exit %s, %s response bytes).\n" "$status" "$(wc -c </tmp/response)" >&2
            cat /tmp/php.log /tmp/response >&2
            exit 1
        fi
        echo "Installer database setup form rendered."
    ' <<'PHP'
<?php
$_GET['url'] = 'installer/setup_db';
$_SERVER['PHP_SELF'] = '/index.php';
$_SERVER['REQUEST_METHOD'] = 'GET';
require 'webroot/index.php';

if (!App::import('Core', array('Object', 'String')) ||
    CakeString::insert('Hello :name', array('name' => 'WPKG')) !== 'Hello WPKG') {
    fwrite(STDERR, "Renamed CakePHP core classes could not be loaded.\n");
    exit(1);
}
if (PHP_VERSION_ID < 70000 && (!class_exists('Object', false) || !class_exists('String', false))) {
    fwrite(STDERR, "Legacy CakePHP class aliases are missing.\n");
    exit(1);
}
PHP
