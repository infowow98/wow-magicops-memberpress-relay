#!/usr/bin/env bash
# Deploy + configure wow-magicops-memberpress-relay on wow-wp host.
# Required env: MP_WEBHOOK_SECRET, MP_RELAY_TOKEN
set -eu

WP_PATH="/home/a62523de/public_html"
PLUGIN_DIR="$WP_PATH/wp-content/plugins/wow-magicops-memberpress-relay"
WP_CONFIG="$WP_PATH/wp-config.php"
BACKUP_DIR="$WP_PATH/wp-content/backups"
TS="$(date +%Y%m%d-%H%M%S)"

: "${MP_WEBHOOK_SECRET:?MP_WEBHOOK_SECRET required}"
: "${MP_RELAY_TOKEN:?MP_RELAY_TOKEN required}"

mkdir -p "$BACKUP_DIR"
cp -a "$WP_CONFIG" "$BACKUP_DIR/wp-config.pre-mp-relay-$TS.php"

add_define() {
  local name="$1"
  local value="$2"
  if grep -q "define( '${name}'" "$WP_CONFIG"; then
    echo "wp-config already has ${name}"
    return 0
  fi
  # Insert before "That's all, stop editing!"
  sed -i "/That's all, stop editing! Happy publishing./i define( '${name}', '${value}' );" "$WP_CONFIG"
  echo "added ${name} to wp-config"
}

add_define 'MAGICOPS_MEMBERPRESS_WEBHOOK_SECRET' "$MP_WEBHOOK_SECRET"
add_define 'MAGICOPS_MP_RELAY_TOKEN' "$MP_RELAY_TOKEN"

wp --path="$WP_PATH" plugin activate wow-magicops-memberpress-relay
wp --path="$WP_PATH" plugin get wow-magicops-memberpress-relay --field=status

RELAY_URL="https://worldofwalt.com/wp-json/wow-magicops/v1/memberpress-webhook/${MP_RELAY_TOKEN}"
export WP_PATH RELAY_URL

php <<PHPEOF
<?php
\$wp_path = getenv('WP_PATH');
\$relay_url = getenv('RELAY_URL');
require \$wp_path . '/wp-load.php';
\$webhooks = get_option('mpdt_webhooks', []);
if (!is_array(\$webhooks)) { \$webhooks = []; }
\$updated = false;
foreach (\$webhooks as \$i => \$wh) {
  if (!is_array(\$wh) || empty(\$wh['url'])) continue;
  if (strpos(\$wh['url'], 'my.worldofwalt.com/api/webhooks/memberpress') !== false) {
    \$webhooks[\$i]['url'] = \$relay_url;
    \$updated = true;
    echo "updated webhook index \$i to relay URL\n";
  }
}
if (!\$updated) {
  echo "WARNING: no existing MagicOps prod webhook found in mpdt_webhooks\n";
  echo "target relay URL: \$relay_url\n";
} else {
  update_option('mpdt_webhooks', \$webhooks);
  echo "mpdt_webhooks saved\n";
}
PHPEOF

echo "relay endpoint: $RELAY_URL"
echo "deploy complete"
