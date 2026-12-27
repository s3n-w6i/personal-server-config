
FROM python:3.12-slim

ARG ETEBASE_REF=master

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    ETEBASE_DATA=/data \
    PATH="/usr/local/bin:$PATH"

# Install git and clone Etebase
RUN apt-get update && \
    apt-get install -y --no-install-recommends git ca-certificates && \
    rm -rf /var/lib/apt/lists/* && \
    git clone https://github.com/etesync/server.git /opt/etebase && \
    cd /opt/etebase && \
    git checkout "${ETEBASE_REF}"

WORKDIR /opt/etebase

# Install Etebase and its dependencies from pyproject.toml
RUN pip install --no-cache-dir uv && \
    uv pip install --system .

# Create persistent data directories
RUN mkdir -p /data/media /data/static /etc/etebase-server

# Entrypoint
RUN cat > /usr/local/bin/entrypoint.sh <<'EOF'
#!/bin/sh
set -eu

DATA="${ETEBASE_DATA:-/data}"
CONFIG="$DATA/etebase-server.ini"
CONFIG_LINK="/etc/etebase-server/etebase-server.ini"

if [ ! -f "$CONFIG" ]; then
    cat > "$CONFIG" <<CONFIG_EOF
[global]
secret_file = $DATA/secret.txt
debug = false
static_root = $DATA/static
media_root = $DATA/media

[allowed_hosts]
allowed_host1 = ${ETEBASE_ALLOWED_HOST:-*}

[database]
engine = django.db.backends.sqlite3
name = $DATA/db.sqlite3
CONFIG_EOF
fi

ln -sf "$CONFIG" "$CONFIG_LINK"

cd /opt/etebase

# Initialize/update database and static files.
python manage.py migrate --noinput
python manage.py collectstatic --noinput

# Start ASGI server.
exec uvicorn etebase_server.asgi:application \
    --host 0.0.0.0 \
    --port 8000 \
    --proxy-headers \
    --forwarded-allow-ips="*"
EOF

RUN chmod +x /usr/local/bin/entrypoint.sh

EXPOSE 8000

VOLUME ["/data"]

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
