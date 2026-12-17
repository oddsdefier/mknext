---
"mknext": minor
---

Switch generated class helpers from `cn` to `cnfast`.
Convert standard `cn`, `clsx`, and `tailwind-merge` helpers in `lib/utils` and `src/lib/utils` during `sync` and `migrate`.
Preserve custom helpers and packages still referenced in source files.
Enable `minimumReleaseAgeStrict: true` in new apps and require it in `mknext audit`.
Update `mknext sync` to require pnpm, preserve `package.json` `type`, custom scripts, unrelated dependency ranges, and `lint-staged` commands, install pinned packages, format only managed configs, and restore managed files on failure.
