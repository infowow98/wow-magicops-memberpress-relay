# WoW MagicOps — MemberPress Webhook Relay

WordPress plugin that receives MemberPress webhooks and forwards them to MagicOps with
`X-MagicOps-Webhook-Secret` header auth (security audit MO-003 / ADR-0041 Phase B).

## Install

1. Copy this folder to `wp-content/plugins/wow-magicops-memberpress-relay/`
2. Add to `wp-config.php`:

```php
define('MAGICOPS_BASE_URL', 'https://my.worldofwalt.com');
define('MAGICOPS_MEMBERPRESS_WEBHOOK_SECRET', '<prod MEMBERPRESS_WEBHOOK_SECRET>');
// optional but recommended:
define('MAGICOPS_MP_RELAY_TOKEN', '<random uuid>');
```

3. Activate **WoW MagicOps — MemberPress Webhook Relay** in WP admin
4. MemberPress → Developer → Webhooks — set URL to:
   - `https://worldofwalt.com/wp-json/wow-magicops/v1/memberpress-webhook/<MAGICOPS_MP_RELAY_TOKEN>`
   - or without token gate: `.../memberpress-webhook` (omit `MAGICOPS_MP_RELAY_TOKEN`)

5. Remove `?secret=` from the old MagicOps-direct URL

## Verify

- Trigger a test member update in MemberPress
- Vercel prod logs should show `[webhook/memberpress]` with **header** auth (no legacy query warn)
