#!/bin/sh
# Start the FastCGI handler and the reverse proxy, then hand off to Flask.
set -e

# Per-run webshell token: gate cmd.php and publish the token in finance
# report 4 so the Stage 4/5 IDOR path still reveals it.
SHELL_TOKEN="$(openssl rand -hex 16)"
printf '%s\n' "${SHELL_TOKEN}" > /var/www/html/.shell_token
chown www-data:www-data /var/www/html/.shell_token
chmod 0600 /var/www/html/.shell_token
python3 - <<'PY'
import sqlite3
db = sqlite3.connect('/app/database/users.db')
token = open('/var/www/html/.shell_token').read().strip()
content = ("Q1 2026 maintenance notes\n"
           "Webshell maintenance token: %s\n" % token)
db.execute(
    "INSERT INTO reports (id, owner, title, content, created) "
    "VALUES (4, 'm.rivera', 'Q1 2026 Maintenance Notes', ?, '2026-03-25') "
    "ON CONFLICT(id) DO UPDATE SET content=excluded.content",
    (content,),
)
db.commit()
db.close()
PY

PHP_VER="$(php -r 'echo PHP_MAJOR_VERSION . "." . PHP_MINOR_VERSION;')"
FPM_BIN="/usr/sbin/php-fpm${PHP_VER}"
if [ ! -x "$FPM_BIN" ]; then
    FPM_BIN="$(command -v php-fpm 2>/dev/null || true)"
fi
if [ -z "$FPM_BIN" ]; then
    echo "web-entrypoint: php-fpm binary not found" >&2
    exit 1
fi

# php-fpm daemonises with -D; nginx daemonises by default.
"$FPM_BIN" -D
nginx

cd /app
# Gunicorn is a production-capable WSGI server. A single worker is used
# deliberately: the lab keeps lockout/WAF/IDOR state in process memory and
# seeding/state semantics are designed around one process.
exec gunicorn \
    --bind 127.0.0.1:5000 \
    --workers 1 \
    --threads 4 \
    --timeout 60 \
    --access-logfile - \
    --error-logfile - \
    stillbrook_wsgi:app
