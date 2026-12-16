# Ginata Cloud and mobile

Create a private **Ginata Development** environment in ChatGPT under Settings → Codex Cloud → Environments. Connect both GitHub repositories and choose main.

| Checkout | Responsibility |
| --- | --- |
| ginataapp-debug/Ginata.application | Flutter, marketing, admin web and release handoff |
| xjijou/Ginata | Production API source and backend tests |

Both repositories contain overlapping files. Use the paths above for changes. Keep the two working directories separate. OpenAI's hosted workspace has its own filesystem. The Windows D drive, Android signing key, phone and backup vault stay on the connected PC.

## Paste this into environment setup

> Prepare an isolated Linux workspace with Git, curl, unzip, xz-utils, libglu1-mesa, Python 3.11 with venv, and the two checked-out repositories. In Ginata.application run bash scripts/codex-cloud.sh setup /absolute/path/to/Ginata and then bash scripts/codex-cloud.sh test /absolute/path/to/Ginata using the actual API checkout path. Do not provision production secrets. Report all failures and skipped tests. Do not deploy, send mail or run production migrations.

Setup needs network access to GitHub, Flutter artifact storage, pub.dev and Python package indexes. Tests use SQLite. PostgreSQL-only cases require a separate disposable instance. Review the result before publishing the environment. Keep access private. Use standard task approvals. Open the environment from your phone to start a cloud task.

## First task

> Read docs/handoff.md and docs/codex-mobile.md in Ginata.application. Check the head revisions in both repositories. Reproduce the calendar View layout test and former staff history tests in isolation. Report test counts, skips and next steps. Keep M-Pesa deferred. Do not deploy or modify production. If a change is needed, use a codex/ branch and draft PR. Update the handoff for any code changes.

Cloud tasks run from the published setup and repository state. Use a new task to pick up recent commits. Do not assume an existing local conversation or uncommitted work has moved to the cloud.

## Local Windows work from Android

If the workspace permits Remote, open desktop Settings → Connections → Control this PC → Set up. Use your own phone to scan the QR code and approve on both devices with the same account and workspace. In ChatGPT on Android open Codex or Remote, select the connected PC and the Ginata project. Keep the PC awake and online. Use this route for Android USB, signing and D-drive files. If Android reports that Remote is disabled by the workspace admin, ask the owner to enable it before pairing.

[Official cloud setup](https://developers.openai.com/codex/cloud) · [Mobile setup](https://developers.openai.com/codex/remote)
