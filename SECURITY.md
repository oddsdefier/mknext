# Security

## Report a vulnerability

Open a private security advisory on the `oddsdefier/mknext` repository.
Do not open a public issue for a vulnerability.

Include the mknext version, your operating system, and the steps to reproduce.
Expect a first reply in seven days.

## Supported versions

We fix only the latest release.

## Scope

The remote installer clones the newest `v*` release tag (`vX.Y.Z`) over HTTPS with no pinned commit or SHA-256 checksum.
Report any way to make mknext install an invalid tag or unexpected source.
Report any way to bypass production environment guards.
