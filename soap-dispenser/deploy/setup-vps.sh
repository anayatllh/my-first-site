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

# --- পোর্ট 80-তে অন্য কোনো ওয়েব সার্ভার/প্যানেল আছে কি না ------------------
if command -v ss >/dev/null; then
  holder="$(ss -ltnp 2>/dev/null | awk '$4 ~ /[:.]80$/' | grep -o 'users:(("[^"]*"' | head -1 | cut -d'"' -f2 || true)"
  if [ -n "$holder" ] && [ "$holder" != "nginx" ]; then
    fail "পোর্ট 80 এখন '$holder' ব্যবহার করছে (যেমন CloudPanel, CyberPanel, Coolify বা Apache)।
আগের সাইট যেন না ভাঙে তাই স্ক্রিপ্ট থেমে গেল। README-এর 'প্যানেল থাকলে' অংশ দেখুন।"
  fi
fi

# --- nginx ইনস্টল ---------------------------------------------------------
export DEBIAN_FRONTEND=noninteractive
need=""
command -v nginx >/dev/null || need="$need nginx"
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
