# COMMITS.md — chio-ci-actions

Composite GitHub Actions referenced by every downstream repo's
`ci.yml` and `release.yml`. Nothing gets published — the
`@v0.1.0` tag is what downstream workflows reference. Target first
ship tag: `v0.1.0`.

---

## 1. chore: scaffold composite-actions repo

**Body.** `LICENSE`, `.gitignore`, and the two empty action
directories. No package.json — this repo's artefact is the git tag
itself. Wave 5.1.

**Files.**

- `LICENSE`
- `.gitignore`

---

## 2. feat: setup-chio composite action with build, prebuilt, cached modes

**Body.** `setup-chio` installs Bun + Node, produces a working `chio`
binary, and exports `CHIO_BIN` for downstream steps. Three modes:
`build` (PRs that touch arc; cargo build + cache keyed on arc's
Cargo.lock), `prebuilt` (pulls a release asset from
`<release-repo>@<chio-version>`), `cached` (chained jobs with
`CHIO_BIN` already set). Wave 5.1.

**Files.**

- `setup-chio/action.yml`

---

## 3. feat: publish-chio composite for npm, docker, vsix artefacts

**Body.** Wraps the full supply-chain flow for a single artefact:
reproducible build (pinned toolchain, `SOURCE_DATE_EPOCH` from tag,
normalised mtimes, `TZ=UTC`, `LC_ALL=C`), pack via `npm pack` /
`docker buildx` / `vsce package`, publish via
`npm publish --provenance` / `docker push` (GHCR) / `vsce publish`,
sign with Sigstore (npm native provenance; Docker uses `cosign sign`;
VSIX uses `cosign sign-blob`), upload the artefact for the calling
workflow's SLSA L3 generator job. Wave 5.5.

**Files.**

- `publish-chio/action.yml`
- `scripts/verify-release-lib.sh` — shared verification helpers
  downstream `scripts/verify-release.sh` can source.

---

## 4. ci: release workflow that tags the composite actions

**Body.** Minimal release workflow: on push of `v*.*.*`, create a
GitHub Release pointing at the current commit so downstream
`uses: <GH_ORG>/chio-ci-actions/publish-chio@v0.1.0` resolves
cleanly. Actions in this repo are not versioned independently
(one tag covers both `setup-chio` and `publish-chio`). Wave 5.5.

**Files.**

- `.github/workflows/release.yml`

---

## 5. docs: README with input/output tables and SLSA integration notes

**Body.** Documents every input and output for both actions, the
caching strategy for `setup-chio` (cargo registry + binary cache
keyed on arc's Cargo.lock), the SLSA L3 job-level generator
requirements (must be invoked at top-level workflow, not inside the
composite), and the "swap owner/ for your GH org" placeholder
marker. Wave 5.5.

**Files.**

- `README.md`
