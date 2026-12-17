---
"mknext": minor
---

Switch generated class helpers from `cn` to `cnfast`.
Convert standard `cn`, `clsx`, and `tailwind-merge` helpers in `lib/utils` and `src/lib/utils` during `sync` and `migrate`.
Preserve custom helpers and packages still referenced in source files.
Enable `minimumReleaseAgeStrict: true` in new apps, apply the 72-hour strict release-age check to `shadcn eject` during `mknext create`, and require `minimumReleaseAgeStrict: true` in `mknext audit`.
Update `mknext sync` to require pnpm, preserve `package.json` `type`, custom scripts, unrelated dependency ranges, and `lint-staged` commands, install pinned packages, format only managed configs, and restore managed files on failure, including removing newly created `tools/oxlint/anti-slop`.
Use POSIX `grep -Fxq` without requiring `rg` during `mknext sync`.
Create missing managed files during `mknext migrate` instead of exiting early.
Run `build` after `typecheck` in `mknext ci --ci github`.
Verify that `block-ai-pr-attribution.sh` is executable during guard hook verification.
Switch `strip-ai-pr-body.yml` from `pull_request_target` to `pull_request` with a same-repository guard.
