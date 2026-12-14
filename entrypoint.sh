#!/bin/sh
set -e

UI_ENABLE="${UI_ENABLE:-1}"
UI_PORT="${UI_PORT:-8090}"
UI_AUTH="${UI_AUTH:-0}"

# NAT masquerade for container gateway mode
iptables -t nat -C POSTROUTING -j MASQUERADE 2>/dev/null || iptables -t nat -A POSTROUTING -j MASQUERADE

if [ $# -gt 0 ]; then
  exec "$@"
fi

if [ "$UI_ENABLE" = "0" ] || [ "$UI_ENABLE" = "false" ]; then
  # Legacy mode (original wiktorbgu/nfqws2-mikrotik behavior)
  if [ ! -f /opt/zapret2/config ]; then
      cp /opt/zapret2/config.default /opt/zapret2/config
      sed -i 's/^NFQWS2_ENABLE=.*/NFQWS2_ENABLE=1/' /opt/zapret2/config
      sed -i 's/^[#]*FWTYPE=.*/FWTYPE=nftables/' /opt/zapret2/config
  fi
  echo "NFQWS2 $(/opt/zapret2/nfq2/nfqws2 --version)"
  /opt/zapret2/init.d/sysv/zapret2 start
  exec sleep infinity
fi

# UI mode (nfqws2-keenetic layout + zemidala/nfqws2-ui)
mkdir -p /etc/nfqws2/lists /etc/nfqws2/lua /etc/nfqws2/blobs /etc/nfqws-ui /var/log /var/run

if [ ! -f /etc/nfqws2/nfqws2.conf ]; then
  DEFAULT_IFACE=$(ip -4 route show default | awk '{print $5; exit}')
  : "${DEFAULT_IFACE:=eth0}"
  sed "s|^ISP_INTERFACE=.*|ISP_INTERFACE=\"$DEFAULT_IFACE\"|" \
    /etc/nfqws2.default/nfqws2.conf > /etc/nfqws2/nfqws2.conf
fi

# Seed lists if missing (preserves user edits on mounted volume)
for f in /etc/nfqws2.default/lists/*; do
  [ -f "$f" ] || continue
  base=$(basename "$f")
  [ -f "/etc/nfqws2/lists/$base" ] || cp "$f" "/etc/nfqws2/lists/$base"
done

# Ensure lua scripts and blobs are present
for f in /opt/zapret2/lua/*.lua /usr/share/nfqws-ui/nfqws-ui.lua; do
  [ -f "$f" ] || continue
  ln -sf "$f" "/etc/nfqws2/lua/$(basename "$f")"
done
for f in /etc/nfqws2.default/blobs/* /opt/zapret2/files/fake/*; do
  [ -f "$f" ] || continue
  base=$(basename "$f")
  [ -e "/etc/nfqws2/blobs/$base" ] || ln -sf "$f" "/etc/nfqws2/blobs/$base"
done

# Configure UI auth
AUTH_JSON="false"
if [ "$UI_AUTH" = "1" ] || [ "$UI_AUTH" = "true" ]; then
  AUTH_JSON="true"
  if [ -n "$UI_PASSWORD" ]; then
    echo "root:$UI_PASSWORD" | chpasswd
  fi
fi

cat > /etc/nfqws-ui/web.json <<EOF
{"port":$UI_PORT,"https_port":null,"legacy_port":null,"auth":$AUTH_JSON}
EOF

# Generate lighttpd config for nfqws2-ui
cat > /etc/lighttpd/lighttpd.conf <<EOF
server.modules = (
  "mod_cgi",
  "mod_rewrite",
  "mod_setenv"
)
server.document-root = "/www"
server.port = $UI_PORT
server.bind = "0.0.0.0"
server.username = ""
server.groupname = ""
server.pid-file = "/var/run/lighttpd.pid"
mimetype.assign = (
  ".html" => "text/html; charset=utf-8",
  ".css"  => "text/css; charset=utf-8",
  ".js"   => "application/javascript; charset=utf-8",
  ".json" => "application/json; charset=utf-8",
  ".svg"  => "image/svg+xml",
  ".png"  => "image/png",
  ".ico"  => "image/x-icon"
)
cgi.assign = ( ".php" => "/usr/bin/php-cgi" )
static-file.exclude-extensions = ( ".php" )
setenv.set-environment = ( "PATH" => "/usr/sbin:/usr/bin:/sbin:/bin" )
index-file.names = ( "index.html" )
server.error-handler-404 = "/nfqws-ui/index.html"
url.rewrite-once = ( "^/(.*)" => "/nfqws-ui/\$1" )
\$HTTP["url"] =~ "^/(nfqws-ui/)?(index\.html)?(\?.*)?$" {
  setenv.add-response-header = ( "Cache-Control" => "no-cache" )
}
EOF

echo "NFQWS2 $(/usr/bin/nfqws2 --version)"
/etc/init.d/nfqws2-keenetic start || echo "Warning: nfqws2 failed to start on boot, check config in Web UI"

echo "Starting nfqws2-ui on port $UI_PORT (auth=$AUTH_JSON)..."
exec lighttpd -D -f /etc/lighttpd/lighttpd.conf
