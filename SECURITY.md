# Security

## Report a problem

Use **Security > Report a vulnerability** on the GitHub page of this repository. Please do not open a public issue. Only the latest release is supported.

## What DevKit trusts

- **This repository and GitHub.** The start command runs the latest release as administrator. Whoever controls this repository controls that script. The owner account must use two-factor authentication, and releases are built only by GitHub Actions from a tag on `main`. Since v0.2.0 each release carries a build attestation: `gh attestation verify devkit.ps1 --repo keremuss/dev-kit`. It proves where the file was built, not that the code is harmless.
- **winget and its package list.** winget checks the hash of every installer; DevKit never turns that off.

## What DevKit does not trust

- **Lists.** Size, count, format and version are checked. Only ids that exist in the built-in catalog are used, and the winget id always comes from the catalog.
- **User names.** Checked against GitHub's rules before an address is built.

DevKit stores no passwords or tokens and sends no usage data.

## Bad release: how to go back

1. `gh release delete vX.Y.Z --yes`. The previous release becomes "latest" at once, so the public command serves it again.
2. Check: `curl.exe -sIL https://github.com/keremuss/dev-kit/releases/latest`
3. Fix, then publish a new version number. Never reuse a tag.

To try a version without reaching users, tag it as a pre-release, for example `v1.2.0-rc.1`.
