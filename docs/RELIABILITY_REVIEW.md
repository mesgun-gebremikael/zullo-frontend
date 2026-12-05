# Slow storage and network review — 2026-12-05

## Reproduced risks and corrections

The account/block clients previously applied deadlines only after reading native secure storage. A native read that never finished could leave loading/saving pending forever. Token reads now have a separate five-second deadline, retain account-generation checks, and cannot issue a late HTTP request after the caller has timed out. BlockService also reuses one default HTTP transport rather than allocating an unclosed client per service instance; injected clients remain caller-owned.

KnownPurchaseRecovery coalesces foreground work. Previously a stuck identity read, pending-record read or provider synchronization held its single-flight Future forever and prevented every later foreground retry. Storage reads now have five-second deadlines and provider sync has a thirty-second outer deadline. Failure releases the single-flight slot while preserving the original guard. Late completion does not resume the expired recovery path. No purchase/restore/clear operation or local entitlement is introduced.

MessagesService now bounds secure token and account-identity reads, verifies the initiating account before/after waits, and applies the missing legacy thread/read-status HTTP deadlines. This lets ChatPage release read-status work and supports explicit retries with the original client message ID. No automatic resend is added; the existing server idempotency remains authoritative.

## Limits and safety

A Future deadline does not cancel a native keystore operation or prove that a network request never reached the server. An operation that times out after HTTP transmission may already have committed; refresh/retry and server idempotency must handle that uncertainty. Storage-timeout regressions specifically prove that no HTTP request starts after a timed-out token read. Underlying device/plugin failures still require phone validation.

Purchase recovery deadlines do not resolve receiptless interruptions, clear guards or activate checkout. Native billing remains disabled pending owner configuration, authoritative recovery and actual sandbox checks. No external accounts, mail delivery or production configuration were changed.

## Verification

Fake-clock tests reproduce stalled reads and late completions without wall-clock sleeps. They verify timeout/retry, coalescing, account isolation, unchanged purchase guards, and stable client message IDs. Existing account, block, payment-recovery and chat/widget tests remain part of the final full-suite run. Final counts/revisions are recorded in PROJECT_MEMORY.md.

Backend image-provider response streaming and cancellation are documented separately in the companion backend review.

Final local verification:536 full Flutter tests and358 backend Release tests passed; analyzer clean. No backend tests skipped/compiler warnings. New native/build CI must be checked on the uploaded revisions.
