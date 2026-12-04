# ZULLO release readiness — 2026-12-05

This tracks code verification separately from owner/store/device work. Passing automated checks does not activate a production feature or prove real-phone behavior.

## Work that can continue without store accounts

- Fix reproducible account, profile, chat, purchase-guard and background-worker defects with regression tests.
- Validate all40 UI/native-notification languages and generated server push/email catalogs.
- Build Android, iOS simulator and web in CI; inspect results on the exact revision.
- Maintain verified server entitlement/receipt ownership, account isolation and explicit failure/retry handling.
- Keep registration closed when SMTP cannot deliver; never substitute unverified accounts.

## Current integration gates

| Gate | Required before launch |
| --- | --- |
| Store ownership | Owner creates Apple/Google developer accounts, accepts agreements, completes identity/tax/payout requirements. No account/fee created by the agent. |
| Signing and native configuration | Owner-controlled Android release signing, Apple provisioning, correct app IDs and APNs/Firebase configuration. CI simulator/debug builds do not replace this. |
| Actual purchases | Store products and RevenueCat integration; resolve authoritative receiptless interruption recovery; sandbox success/cancel/pending/restart/offline/refund/restore/account-switch tests. Never unlock an uncertain purchase by timing, product history or balance changes. |
| Verification email | Owned domain, provider/DNS/TLS configuration, secret delivery credentials and real inbox/code/resend/error tests. Forty localized templates are implemented; SMTP remains unconfigured. |
| Real phones | iPhone/Android tests for GPS travel/resume, photos, notifications in background/terminated states, gestures and frame timing in profile/release builds. |
| Operations and policy | Approved legal/support pages, store declarations, production monitoring, provider backups/restore and staged rollout. Isolated database tests do not configure real backups. |

## This review

- Profile account-change invalidation: immediately remove old mounted profile photos/details; keep covered-route and relation-access behavior safe. Use existing localized gallery controls and distance labels.
- Pending receipt integrity: reject a receipt whose product, transaction identity, store or identity namespace is inconsistent with its saved attempt. Preserve the unresolved guard and its data; never infer or grant payment rights locally. Legacy exact receipts and provider aliases remain compatible.
- Subscription background verification: ensure repeatedly failing accounts cannot indefinitely monopolize a bounded reconciliation batch. Failures must not become successful verification timestamps or grant access.

Detailed test counts and revisions are recorded in PROJECT_MEMORY.md after the final run. External accounts, actual checkout, provider mail and production deployment remain separate gates. No paid services, customer charges or production database changes are part of this review.

Local final verification:520 Flutter tests and353 backend Release tests passed; analyzer clean. No backend tests skipped or compiler warnings. Catalog/native configuration checks passed. Latest Android/iOS/web CI is assessed separately by revision.
