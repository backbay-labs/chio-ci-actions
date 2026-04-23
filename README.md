# chio-ci-actions

Reusable GitHub Actions for the Chio ecosystem. Currently houses one composite
action: `setup-chio`.

## Actions in this repo

| Action | Purpose |
|--------|---------|
| `setup-chio` | Install toolchain + make `chio` available on `$PATH`. Used by CI. |
| `publish-chio` | Reproducible build + SLSA L3 provenance + Sigstore sign + publish. Used by release workflows (Wave 5.5). |

## `setup-chio`

Installs Bun + Node, makes a working `chio` binary available on `$PATH`, and
exports `CHIO_BIN` for downstream steps.

### Modes

| Mode       | Use when                                                   |
|------------|------------------------------------------------------------|
| `build`    | PRs that touch `arc/`, or CI in repos that check out arc.  |
| `prebuilt` | Production releases — pulls a release asset. (Wave 5.5.)   |
| `cached`   | Chained jobs that already populated `CHIO_BIN`.            |

### Usage

```yaml
- uses: actions/checkout@v4

# mode=build expects the arc source tree at ./arc (configurable via arc-path).
- uses: actions/checkout@v4
  with:
    repository: owner/arc
    path: arc
    ref: main

- uses: owner/chio-ci-actions/setup-chio@v0.1.0
  with:
    mode: build
    arc-path: arc

- run: chio --version
```

For prebuilt:

```yaml
- uses: owner/chio-ci-actions/setup-chio@v0.1.0
  with:
    mode: prebuilt
    release-repo: owner/arc
    chio-version: v0.1.0
```

### Inputs

| Input          | Default    | Description                                                   |
|----------------|------------|---------------------------------------------------------------|
| `mode`         | `build`    | `build`, `prebuilt`, or `cached`.                             |
| `arc-path`     | `arc`      | Path to the arc checkout (mode=build).                        |
| `chio-version` | ``         | Release tag for mode=prebuilt.                                |
| `release-repo` | `owner/arc`| Repo slug hosting the release asset.                          |
| `bun-version`  | `1.3.0`    | Bun version.                                                  |
| `node-version` | `22`       | Node major version.                                           |

### Outputs

| Output     | Description                                  |
|------------|----------------------------------------------|
| `chio-bin` | Absolute path to the installed chio binary.  |

### Caching

`mode=build` caches both the cargo registry and the compiled binary. The
binary cache is keyed on `arc/Cargo.lock`; if it hits, the cargo build is
skipped and the action short-circuits to the version probe.

## `publish-chio`

Composite action that wraps the full supply-chain flow for a single artifact:

1. Reproducible build (pinned Node/Bun, `SOURCE_DATE_EPOCH` from tag, normalised mtimes, `TZ=UTC`, `LC_ALL=C`).
2. Pack the artifact (`npm pack`, `docker buildx`, or `vsce package`).
3. Publish (`npm publish --provenance`, `docker push` to GHCR, or `vsce publish`).
4. Sign with Sigstore: npm provenance is native; Docker uses `cosign sign`; VSIX uses `cosign sign-blob`.
5. Upload the artifact so the calling workflow can feed it to the SLSA L3 generator reusable workflow at job level.

### Inputs (high level)

| Input | Purpose |
|-------|---------|
| `artifact-type` | `npm`, `docker`, or `vsix`. |
| `package-name` | npm package name, image ref, or extension id. |
| `tag` | Defaults to `github.ref_name`. |
| `node-version` / `bun-version` | Pinned toolchain. |
| `build-command` | Shell command that fills `dist/`. Default `bun run build`. |
| `working-directory` | Package root. |
| `docker-image` / `docker-context` / `docker-file` | Docker only. |
| `vsce-publish` | If `true`, runs `vsce publish`; otherwise just packages the .vsix. |
| `dry-run` | If `true`, builds + packs but does not publish. |

### Outputs

| Output | Description |
|--------|-------------|
| `artifact-path` | Absolute path (or image ref for Docker). |
| `artifact-sha256` | Hex sha256 (or image digest for Docker). |
| `source-date-epoch` | The epoch used for the build. |

### SLSA L3 provenance

The composite uploads the built artifact; the calling workflow is responsible
for invoking the SLSA reusable generator at job level (required by SLSA to
satisfy L3 isolation):

- npm: `slsa-framework/slsa-github-generator/.github/workflows/generator_nodejs_slsa3.yml`
- Docker: `slsa-framework/slsa-github-generator/.github/workflows/generator_container_slsa3.yml`
- VSIX: `slsa-framework/slsa-github-generator/.github/workflows/generator_generic_slsa3.yml` (VSIX is not a first-class generator target).

### Required secrets / permissions

`publish-chio` itself does no secret handling beyond what the downstream
workflow provides. Workflows that call it must declare:

```yaml
permissions:
  contents: read
  id-token: write   # required for npm --provenance, cosign keyless, SLSA generator
  packages: write   # GHCR push (docker only)
  attestations: write
```

Secrets (conditionally required):

| Secret | Needed for |
|--------|------------|
| `NPM_TOKEN` | `npm publish` when not using npm Trusted Publishers. |
| `VSCE_PAT` | `vsce publish` to the VS Code Marketplace. |
| `GITHUB_TOKEN` (built-in) | GHCR login. |

## Placeholder

Every reference to `owner/chio-ci-actions` and `owner/arc` in downstream
workflows is a placeholder — swap in your GitHub org once the repos are
pushed.

## License

Apache-2.0. See `LICENSE`.
