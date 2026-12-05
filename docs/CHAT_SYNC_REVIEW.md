# Conversation cache invalidation — 2026-12-05

A reproduced defect left a peer's in-flight history Future registered after `clearThread` removed its stored history. A newly authorized history load after block/rematch could join the obsolete request instead of issuing a fresh request, then receive the old relation-revision failure.

Clearing a thread now removes only that peer's pending deduplication entry as well as saved history. Existing callers retain the old Future and their session/relation checks. A replacement caller starts fresh; the existing identity guard in `whenComplete` ensures the old completion cannot evict that new request. Other conversations continue to share their own in-flight work.

Two regressions verify replacement while old work is pending, old-completion isolation, returned new history and unrelated-peer coalescing. The first regression failed against the baseline.42 targeted cache/chat/account tests passed and affected-file analysis is clean. Full-suite and exact-revision CI results are tracked in the review report and PR.

The refresh coordinator's existing coalescing/failure-retry behavior was also inspected. A proposed queued unread-event account-switch leak was not reproduced: broadcast listener timing and captured account-generation checks protect the reviewed path. No speculative change was made to those services.

No network provider, entitlement, data schema, paid account or production setting was changed. Real-phone validation and existing purchase/provider launch gates remain separate.
