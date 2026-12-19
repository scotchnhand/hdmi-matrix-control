# iOS Session Lifetime and Persistence Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the High and Medium audit findings while preserving current UI and device behavior.

**Architecture:** Give each connection an explicit session identity and cancellation boundary. Coalesce refreshes, preserve the client's serial hardware queue, and isolate disk and credential persistence from the main actor. Keep the Low rendering optimization deferred.

**Tech Stack:** SwiftUI Observation, Swift concurrency, Foundation, Security, XCTest, Swift Package Manager, Xcode.

**Spec:** The audit and implementation request in this conversation; this document captures their binding scope.

## Global Constraints

- Do not implement the Low rendering optimization.
- Never send test traffic to real matrix hardware; use controlled fakes and demo mode.
- Preserve serial device access and existing protocol behavior; read docs/PROTOCOL.md before editing device commands.
- Keep credentials out of tracked files and cache payloads.
- Publish on a feature branch against main, never push directly to main; default PR to draft.
- Use a fresh implementation sub-agent per task, followed by independent task review, then a whole-branch review.

## Review Focus

- A prior host's command, read, failure, or cache load must not mutate the new session.
- Cancellation while waiting behind another request must never allow hardware operations to overlap.
- Backgrounding and returning must stop and restart polling without duplicate loops.
- Rapid refresh triggers must coalesce without permanently suppressing later refreshes.
- Credential failures must remain visible and must not reconnect using incompletely persisted settings.

---

### Task 1: Session ownership, polling lifecycle, and request cancellation

**Files:** Modify ios-app/HDMIMatrix/MatrixStore.swift, ios-app/HDMIMatrix/HDMIMatrixApp.swift, ios-app/MatrixKit/Sources/MatrixKit/MatrixClient.swift; add focused tests under ios-app/MatrixKit/Tests/MatrixKitTests/ and an app-store test harness as needed.

**Interfaces:** Preserve public MatrixService command signatures. Introduce an awaited polling lifetime and explicit session invalidation; keep manual refresh available. Make store logic testable through a package test target or focused app unit-test target, choosing the smallest reliable build integration.

- [ ] Write deterministic suspended-service tests for stale action follow-up success/failure after host replacement, cancelled refresh, and duplicate refresh triggers.
- [ ] Write transport-gated tests for cancellation before queued execution and during active execution; assert no overlapping transport calls and successful later requests.
- [ ] Run the new tests and record the expected failures before implementation.
- [ ] Implement session-scoped actions and counters, generation checks after every suspension, refresh coalescing, scene-driven awaited polling, and cancellation propagation through the serial queue. Cancellation must preserve queue ordering even when transport ignores cancellation.
- [ ] Test background/foreground lifecycle or its underlying lifecycle coordinator, including repeated starts and stops.
- [ ] Run swift test and an iOS app build; self-review and commit using a Conventional Commit.
- [ ] Independent reviewer checks spec compliance and code quality; fix and re-review material findings.

### Task 2: Background cache and credential persistence

**Files:** Modify ios-app/MatrixKit/Sources/MatrixKit/MatrixStateCache.swift, ios-app/HDMIMatrix/MatrixStore.swift, ios-app/HDMIMatrix/ConnectionSettings.swift, ios-app/HDMIMatrix/SettingsView.swift, ios-app/HDMIMatrix/HDMIMatrixApp.swift; add focused persistence tests and helper files as necessary.

**Interfaces:** Preserve cache envelope compatibility and host-key semantics. Introduce serialized asynchronous cache access and asynchronous credential loading/saving. Publish settings revision only after successful persistence; expose errors in settings UI.

- [ ] Add controlled persistence tests for ordered writes, host switch during cache load/save, credential failure, and successful settings publication.
- [ ] Run tests to demonstrate failures before implementation.
- [ ] Move production file I/O and JSON coding off MainActor using a dedicated serial actor. Bind saved snapshots to their captured host/session; prevent stale writes from winning over newer snapshots.
- [ ] Move Keychain reads/writes off MainActor, use status-returning update/add operations, and load credentials asynchronously before connecting. Disable duplicate saves and retain the settings sheet on failure with a clear error.
- [ ] Run focused tests, full swift test, and an iOS app build; self-review and commit.
- [ ] Independent reviewer checks spec compliance and code quality; fix and re-review material findings.

### Task 3: Integrated validation and publication

**Files:** Update docs/ROADMAP.md only if the changes alter planned work; record validation in the PR description.

- [ ] Run whole-branch review against the base commit, checking all High and Medium findings and deferred Low scope.
- [ ] Resolve material review findings and re-run affected checks.
- [ ] Run swift test from ios-app/MatrixKit, repository ruff check ., git diff --check, and Xcode build/UI checks supported by the installed simulator and toolchain. Capture screenshots if settings UI changes visibly.
- [ ] Verify a clean worktree and Conventional Commit history, push a feature branch, and create a draft PR against main with behavior, rationale, tests, and any environment limitations. Do not merge.
