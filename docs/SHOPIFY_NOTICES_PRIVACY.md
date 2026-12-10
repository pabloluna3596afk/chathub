# Shopify notices: local integration and privacy review

This implementation is a local candidate. It has no Shopify/Meta approval, provider smoke evidence or visual approval.

Notifications are off by default. Administrators choose an account-owned WhatsApp inbox and an approved template/language per event. Only text templates with static non-body components are supported. Body parameters map to the minimal order/tracking fields; missing values skip sending. An existing WhatsApp contact identity is required; incoming webhooks never merge contacts by phone or email. Administrators record the explicit customer-to-contact association, source, timestamp and order-notification purpose. Permission is tied to the installation generation and the phone number at grant time. Unchecking permission opts out.

In ChatHub settings, administrators search existing account contacts by name, email or phone. Shopify customer resolution reuses OrderLookup's exact email/phone matching through a customer-only GraphQL query. Unique consistent matches resolve automatically; multiple matches or conflicting identities require an explicit selection by name and contact details. Customer GIDs stay in the request data, with no manual identifier fields in the consent or test forms. Selecting a different contact clears the previous selection and test preview. The new customer lookup endpoint is account-scoped and admin-only.

`orders/paid` records a state-only outcome. Fulfillment notices require successful fulfillment and tracking; technical duplicates share a business key. The webhook processor obtains customer identity and order parameters from the parent order through GraphQL. Missing customers or a mismatched parent order are omitted.

## Required integration

The integration routes are connected, `SendReplyJob` routes `shopify_notice_id` messages through `Shopify::NoticeSending`, and disabled hooks remain available for compliance. Installation changes and webhook processing use a shared shop advisory lock; notice sending and privacy also lock the hook row. The dispatcher expects authenticated topics and an actual Time timestamp; generation must exist in hook settings. The same Message, Whatsapp send service, template processor and provider receipt updates remain authoritative. No new composer or direct provider client is introduced.

Sending persists an uncertain-outcome claim before external I/O. A repeat worker never sends uncertain outcomes automatically. Operators reconcile using the associated Message/provider id; this version offers no resend button. All eligibility is checked again at delivery, including the active installation generation and current consent/template.

## Data inventory and retention

| Store | Contents | Removal |
| --- | --- | --- |
| notice settings | inbox and template mappings | purge when installation lifecycle closes |
| consent | contact reference, HMAC customer key, encrypted evidence including phone snapshot | customer/shop redaction removes contact/evidence; minimal HMAC tombstone prevents replay |
| deliveries | hashed event/business/customer keys, generation, outcome, minimal encrypted order/tracking payload | payload discarded on preparation/skip or expired at 24h; ledger and its owned messages expire at 30 days |
| privacy exports | encrypted scoped consent/notice/message JSON | download requires account admin; expires and purges at 24h |
| Message | rendered template, parameters, delivery id and generation | redaction/retention destroys only owned messages, through normal attachment callbacks |
| ActiveJob/Sidekiq | delivery ids only | missing records make queued preparation inert; no customer payload in this module's job arguments |

Retention jobs are scheduled on event/export creation. Production must monitor job lag and provide a daily catch-up schedule for `Shopify::NoticeRetentionJob`; scheduled execution alone is not evidence of a retention SLA. No Shopify response cache is introduced here. Existing Message search indexes, action cable broadcasts, notifications, external webhooks, backups and the core's identity/order caches need an end-to-end purge review before release. Existing external subscribers cannot be recalled by deleting local records. Reapply redaction records before restoring backups or workers.

Privacy methods scope all queries by installation and customer HMAC. Exports never use a destination email from the webhook. No whole-account/contact/conversation deletion occurs. Data created by other modules remains their owner's purge responsibility. Uninstallation and privacy processing must remain available when feature flags are off. Shop redaction disables this hook and notices before removing owned data.

Privacy requests require the receipt's explicit `generation:`. Consents and exports are scoped by hook and generation, so a delayed g1 request removes or exports g1 without touching a new g2 installation. Shop redaction disables the live hook/settings only when the requested generation is current. Apply `20261209130100` before this code. The connector is unreleased: the new non-null export generation assumes the export table is empty during the initial migration sequence. Pre-release synthetic exports made before this migration must expire or be explicitly purged before applying it; no generation is guessed from a currently reinstalled hook.

A receipt predating all recorded installation history has no attributable generation and is marked stale without applying privacy to the current installation. A shop redaction received without a hook still invalidates pending installation authorizations. Known older generations continue through generation-scoped privacy processing.

The public linking UI removes the nonce fragment before router history is initialized and retains it only in memory. Authentication opens a separate tab; the original tab revalidates DTA before explicit account selection, store/account preview and CSRF-protected confirmation. Tests use approved templates and existing generation-specific consent, preview recipient/content, bind confirmation to that preview and use a durable request UUID. They can run while automatic notices are off. This task's local validation blocks HTTP and stubs the existing WhatsApp transport.

## Release evidence still required

- Isolated schema reload/comparison, Shopify RSpec and local privacy/notice probes passed during the December 9 retake. These use synthetic data and blocked/stubbed provider transport; they do not establish external delivery or a production retention SLA.
- Verify real WhatsApp template approval and provider outcomes with a consented test customer in a development shop.
- Review the real localhost captures at 390px in light mode and obtain user visual approval before a PR.
- Confirm PCD access, owner-approved host/client id, privacy policy/controller contact, subprocessor/backups policy and App Store review materials. TOML is a placeholder example; no Partners configuration was changed.
