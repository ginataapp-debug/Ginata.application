# Claude Code Resume Guide

## Project Location
`e:\ginata Property Management\frontend` (Flutter Web + Android)

## Documents to Read First
1. `docs/EXECUTION-STATE.md` - Current progress
2. `docs/GINATA-DESIGN-DOC.md` - Master specification (if exists)

## Git Branch
`main`

## How to Inspect Latest Work
```bash
git status
git log --oneline -10
```

## How to Continue
1. Read `EXECUTION-STATE.md`
2. Check `git status` for uncommitted changes
3. Verify tests: `flutter test --no-pub`
4. Build: `flutter build web --release` and/or `flutter build apk --release`
5. Commit & push with: `git add . && git commit -m "message" && git push`

## Remaining Requirements
- Android production build
- Push checkpoint commits
- Verify no pending uncommitted work

Last session completed: Light mode theme conversion, all tests passing, web build successful.