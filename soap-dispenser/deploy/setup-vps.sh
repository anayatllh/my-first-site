#!/usr/bin/env bash
# =====================================================================
#  টাচলেস সোপ ডিসপেনসার ল্যান্ডিং পেজ — Hostinger VPS (Ubuntu/Debian)-এ বসানো
#
#  VPS-এর টার্মিনালে (hPanel → VPS → Browser terminal) root হিসেবে চালান:
#
#    ডোমেইন ছাড়া (http://VPS-IP):
#      curl -fsSL <এই ফাইলের raw লিংক> | bash
#
#    ডোমেইন ও ফ্রি HTTPS সহ:
#      curl -fsSL <এই ফাইলের raw লিংক> | bash -s -- example.com you@example.com
#
#  আবার চালালে শুধু পেজের ফাইল আপডেট হয়; nginx সেটিং আগের মতোই থাকে।
#
#  VPS-এ Coolify বা অন্য Docker প্রক্সি পোর্ট 80 দখল করে থাকলে সেটা ছোঁয়া হয় না:
#  পেজটা আলাদা একটি nginx কন্টেইনারে চলে (http://VPS-IP:8090), আর Coolify-র
#  প্রক্সি থাকলে পোর্ট ছাড়া ঠিকানাও পায় (http://soap.VPS-IP.sslip.io বা আপনার ডোমেইন)।
# =====================================================================
set -euo pipefail

REPO="${REPO:-anayatllh/my-first-site}"
BRANCH="${BRANCH:-claude/brave-noether-ecs2el}"
SITE="soap-dispenser"
ROOT="/var/www/$SITE"
DOMAIN="${1:-}"
EMAIL="${2:-}"

say()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
fail() { printf '\n\033[1;31mসমস্যা: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fail "root হিসেবে চালান (sudo -i লিখে তারপর কমান্ডটি দিন)।"
command -v apt-get >/dev/null || fail "এই স্ক্রিপ্ট Ubuntu/Debian VPS-এর জন্য।"
DOMAIN="${DOMAIN#http://}"; DOMAIN="${DOMAIN#https://}"; DOMAIN="${DOMAIN%%/*}"

port_user() { ss -ltnp 2>/dev/null | awk -v p="$1" '$4 ~ ("[:.]" p "$")' | grep -o 'users:(("[^"]*"' | head -1 | cut -d'"' -f2 || true; }
port_busy() { ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]$1\$"; }
public_ip() {
  local ip
  ip="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}')"
  [ -n "$ip" ] || ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
  printf '%s' "$ip"
}

# --- Coolify/Docker সার্ভারে: আলাদা nginx কন্টেইনারে পেজ চালানো ----------------
deploy_docker() {
  local name="$SITE" conf="/etc/$SITE/nginx.conf" img="nginx:1.27-alpine" old port ip host=""
  mkdir -p "/etc/$SITE"
  cat > "$conf" <<'NGINX'
server {
    listen 80;
    server_name _;
    root /usr/share/nginx/html;
    index index.html;
    charset utf-8;
    location / { try_files $uri $uri/ =404; }
    location = /index.html { add_header Cache-Control "no-cache"; }
    location = /config.js  { add_header Cache-Control "no-cache"; }
    gzip on;
    gzip_types text/css application/javascript image/svg+xml;
}
NGINX

  say "nginx কন্টেইনার image নামানো হচ্ছে"
  if ! docker pull -q "$img" >/dev/null 2>&1; then
    img="public.ecr.aws/nginx/nginx:1.27-alpine"
    docker pull -q "$img" >/dev/null || fail "nginx image নামানো গেল না — VPS-এর ইন্টারনেট দেখুন।"
  fi

  # আগের কন্টেইনার থাকলে একই পোর্ট রেখে নতুন করে চালানো
  old="$(docker port "$name" 80/tcp 2>/dev/null | head -1 | awk -F: '{print $NF}' || true)"
  docker rm -f "$name" >/dev/null 2>&1 || true
  port="${PORT:-${old:-8090}}"
  while port_busy "$port"; do port=$((port + 1)); done
  ip="$(public_ip)"

  set -- -d --name "$name" --restart unless-stopped -p "$port:80" \
    -v "$ROOT:/usr/share/nginx/html:ro" -v "$conf:/etc/nginx/conf.d/default.conf:ro"
  if docker network inspect coolify >/dev/null 2>&1; then
    host="${DOMAIN:-soap.$ip.sslip.io}"
    set -- "$@" --network coolify \
      -l traefik.enable=true -l traefik.docker.network=coolify \
      -l "traefik.http.services.$name.loadbalancer.server.port=80" \
      -l "traefik.http.routers.$name-http.rule=Host(\`$host\`)" \
      -l "traefik.http.routers.$name-http.entrypoints=http" \
      -l "traefik.http.routers.$name-http.service=$name"
    if [ -n "$DOMAIN" ]; then
      set -- "$@" \
        -l "traefik.http.routers.$name-https.rule=Host(\`$host\`)" \
        -l "traefik.http.routers.$name-https.entrypoints=https" \
        -l "traefik.http.routers.$name-https.tls=true" \
        -l "traefik.http.routers.$name-https.tls.certresolver=letsencrypt" \
        -l "traefik.http.routers.$name-https.service=$name"
    fi
  fi
  docker run "$@" "$img" >/dev/null || fail "কন্টেইনার চালু করা গেল না।"

  if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow "$port/tcp" >/dev/null || true
  fi

  local ok=""
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if curl -fsS -o /dev/null "http://127.0.0.1:$port/"; then ok=yes; break; fi
    sleep 1
  done
  [ -n "$ok" ] || fail "কন্টেইনার চলছে কিন্তু পেজ খুলছে না — 'docker logs $name' দেখুন।"

  say "হয়ে গেছে! ব্রাউজারে খুলুন:"
  printf '   http://%s:%s\n' "$ip" "$port"
  if [ -n "$host" ]; then
    if [ -n "$DOMAIN" ]; then
      printf '   https://%s  (ডোমেইনের DNS-এ A record %s দিলে কয়েক মিনিটে চালু হবে)\n' "$host" "$ip"
    else
      printf '   http://%s  (Coolify-র প্রক্সি দিয়ে, পোর্ট নম্বর ছাড়া)\n' "$host"
    fi
  fi
  printf '\nদাম/নম্বর বদলাতে: GitHub-এ soap-dispenser/public/config.js বদলে আবার একই কমান্ড চালান।\n\n'
}

# --- পোর্ট 80-তে কে আছে দেখে পথ ঠিক করা ------------------------------------
MODE=nginx
holder=""
command -v ss >/dev/null && holder="$(port_user 80)"
if [ -n "$holder" ] && [ "$holder" != "nginx" ]; then
  if command -v docker >/dev/null && docker info >/dev/null 2>&1 \
     && { [ "$holder" = "docker-proxy" ] || docker ps --format '{{.Ports}}' | grep -qE '[:.]80->'; }; then
    MODE=docker
    say "পোর্ট 80-তে Docker প্রক্সি (যেমন Coolify) চলছে — সেটা না ছুঁয়ে পেজ আলাদা কন্টেইনারে চলবে।"
  else
    fail "পোর্ট 80 এখন '$holder' ব্যবহার করছে (যেমন CloudPanel, CyberPanel বা Apache)।
আগের সাইট যেন না ভাঙে তাই স্ক্রিপ্ট থেমে গেল। README-এর 'প্যানেল থাকলে' অংশ দেখুন।"
  fi
fi

# --- দরকারি প্রোগ্রাম ইনস্টল ------------------------------------------------
export DEBIAN_FRONTEND=noninteractive
need=""
[ "$MODE" = nginx ] && ! command -v nginx >/dev/null && need="$need nginx"
command -v curl  >/dev/null || need="$need curl"
command -v tar   >/dev/null || need="$need tar"
if [ -n "$need" ]; then
  say "ইনস্টল হচ্ছে:$need"
  apt-get update -y
  apt-get install -y $need
fi

# --- GitHub থেকে পেজের ফাইল নামানো -----------------------------------------
say "GitHub থেকে পেজের ফাইল নামানো হচ্ছে ($BRANCH)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
curl -fsSL "https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH" -o "$tmp/src.tgz" \
  || fail "ফাইল নামানো গেল না। ইন্টারনেট বা ব্রাঞ্চের নাম ($BRANCH) দেখুন।"
tar -xzf "$tmp/src.tgz" -C "$tmp"
src="$(find "$tmp" -maxdepth 3 -type d -path "*/$SITE/public" | head -1)"
[ -n "$src" ] && [ -f "$src/index.html" ] || fail "ডাউনলোডে $SITE/public/index.html পাওয়া যায়নি।"

rm -rf "$ROOT.new" "$ROOT.old"
cp -r "$src" "$ROOT.new"
[ -d "$ROOT" ] && mv "$ROOT" "$ROOT.old"
mv "$ROOT.new" "$ROOT"
rm -rf "$ROOT.old"
chown -R www-data:www-data "$ROOT" 2>/dev/null || true
find "$ROOT" -type d -exec chmod 755 {} +
find "$ROOT" -type f -exec chmod 644 {} +
say "ফাইল বসানো হলো: $ROOT"

if [ "$MODE" = docker ]; then
  deploy_docker
  exit 0
fi

# --- nginx সেটিং ----------------------------------------------------------
if [ -d /etc/nginx/sites-available ]; then
  CONF="/etc/nginx/sites-available/$SITE"; LINK="/etc/nginx/sites-enabled/$SITE"
else
  CONF="/etc/nginx/conf.d/$SITE.conf"; LINK=""
fi

if [ -f "$CONF" ] && [ -z "$DOMAIN" ]; then
  say "nginx সেটিং আগেই আছে — শুধু ফাইল আপডেট করা হলো।"
else
  ipv6=""; [ -f /proc/net/if_inet6 ] && ipv6="yes"
  if [ -n "$DOMAIN" ]; then
    names="$DOMAIN"
    if [ "${DOMAIN#www.}" = "$DOMAIN" ] && getent hosts "www.$DOMAIN" >/dev/null 2>&1; then names="$DOMAIN www.$DOMAIN"; fi
    listen="    listen 80;"; [ -n "$ipv6" ] && listen="$listen
    listen [::]:80;"
  else
    names="_"
    other="$(grep -RlE 'listen[^;]*default_server' /etc/nginx/sites-enabled /etc/nginx/conf.d 2>/dev/null | grep -v "$SITE" | grep -v '/default$' || true)"
    [ -z "$other" ] || fail "এই VPS-এ nginx-এ আগে থেকে অন্য একটি ডিফল্ট সাইট আছে ($other)।
ডোমেইন দিয়ে আবার চালান: ... | bash -s -- yourdomain.com you@email.com"
    [ -e /etc/nginx/sites-enabled/default ] && rm -f /etc/nginx/sites-enabled/default
    listen="    listen 80 default_server;"; [ -n "$ipv6" ] && listen="$listen
    listen [::]:80 default_server;"
  fi

  cat > "$CONF" <<NGINX
# টাচলেস সোপ ডিসপেনসার ল্যান্ডিং পেজ — setup-vps.sh তৈরি করেছে
server {
$listen
    server_name $names;

    root $ROOT;
    index index.html;
    charset utf-8;

    location / {
        try_files \$uri \$uri/ =404;
    }
    # দাম বা কনফিগ বদলালে সঙ্গে সঙ্গে যেন দেখা যায়
    location = /index.html { add_header Cache-Control "no-cache"; }
    location = /config.js  { add_header Cache-Control "no-cache"; }
    location ~* \.(png|jpe?g|webp|gif|svg|ico)\$ { expires 30d; }

    gzip on;
    gzip_types text/css application/javascript image/svg+xml;
    add_header X-Content-Type-Options nosniff;
}
NGINX
  [ -n "$LINK" ] && ln -sf "$CONF" "$LINK"
  say "nginx সেটিং লেখা হলো: $CONF"
fi

nginx -t || fail "nginx সেটিংয়ে ভুল — উপরের লেখাটি দেখুন।"
systemctl enable --now nginx >/dev/null 2>&1 || true
systemctl reload nginx

# --- ফায়ারওয়াল ------------------------------------------------------------
if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q "Status: active"; then
  ufw allow 80/tcp >/dev/null; ufw allow 443/tcp >/dev/null
  say "ufw ফায়ারওয়ালে 80 ও 443 পোর্ট খোলা হলো।"
fi

# --- HTTPS (ডোমেইন থাকলে) --------------------------------------------------
url=""
if [ -n "$DOMAIN" ]; then
  url="http://$DOMAIN"
  if [ -n "$EMAIL" ] || [ -d "/etc/letsencrypt/live/$DOMAIN" ]; then
    say "ফ্রি SSL (Let's Encrypt) বসানো হচ্ছে"
    command -v certbot >/dev/null || apt-get install -y certbot python3-certbot-nginx
    dflags=""; for n in $names; do dflags="$dflags -d $n"; done
    if [ -n "$EMAIL" ]; then acct="-m $EMAIL"; else acct="--register-unsafely-without-email"; fi
    if certbot --nginx $dflags --non-interactive --agree-tos $acct --redirect --reinstall; then
      url="https://$DOMAIN"
    else
      printf '\nSSL বসানো যায়নি — ডোমেইনের DNS (A record) এই VPS-এর IP-তে আছে কি না দেখে আবার চালান।\n'
    fi
  fi
else
  ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
  url="http://$ip"
fi

say "হয়ে গেছে! ব্রাউজারে খুলুন: $url"
printf 'দাম/নম্বর বদলাতে: GitHub-এ soap-dispenser/public/config.js বদলে আবার একই কমান্ড চালান।\n\n'
