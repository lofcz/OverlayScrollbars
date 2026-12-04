#!/usr/bin/env bash
# One-time setup: lets .github/workflows/release.yml publish the fork's packages to npm
# through trusted publishing (OIDC), without a token.
#
# Run in your terminal:  bash scripts/setup-npm-trust.sh
# npm login and npm trust open a browser for your 2FA confirmation.
set -euo pipefail

REPO="lofcz/OverlayScrollbars"
WORKFLOW="release.yml"
REGISTRY="https://registry.npmjs.org"
PACKAGES=("@lofcz/overlayscrollbars" "@lofcz/overlayscrollbars-react")

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  echo "Usage: bash scripts/setup-npm-trust.sh"
  echo "Trusts $REPO's $WORKFLOW to publish: ${PACKAGES[*]}"
  echo "Requires npm >= 11.15 and an interactive terminal. A matching trust is skipped."
  exit 0
fi

if [[ ! -t 0 || ! -t 1 ]]; then
  echo "Run this script in your terminal so you can complete npm's browser/2FA prompts." >&2
  exit 1
fi

node -e '
  const [major, minor] = process.argv[1].split(".").map(Number);
  if (!(major > 11 || (major === 11 && minor >= 15))) {
    console.error("npm >= 11.15 required for npm trust. Update npm, then rerun.");
    process.exit(1);
  }
' "$(npm --version)"

# Use your interactive npm session rather than a token supplied by the shell.
unset NPM_TOKEN NODE_AUTH_TOKEN

if ! npm whoami --registry="$REGISTRY" > /dev/null 2>&1; then
  echo "+ npm login --auth-type=web --registry=$REGISTRY"
  npm login --auth-type=web --registry="$REGISTRY"
fi

for pkg in "${PACKAGES[@]}"; do
  echo
  echo "=== $pkg ==="
  # Trusted publishing can only be set up for a package which exists on the registry.
  if ! npm view "$pkg" name --registry="$REGISTRY" > /dev/null 2>&1; then
    echo "$pkg is not on npm yet: publish it once by hand, then rerun." >&2
    exit 1
  fi
  if npm trust list "$pkg" --json --registry="$REGISTRY" 2> /dev/null \
    | node -e '
        let text = "";
        process.stdin.on("data", (chunk) => (text += chunk)).on("end", () => {
          const [repo, file] = process.argv.slice(1);
          let configs = [];
          try {
            configs = text.trim().split(/\r?\n\s*\r?\n/).filter(Boolean).flatMap((value) => JSON.parse(value));
          } catch {}
          process.exit(configs.some((c) => c.type === "github" && c.repository === repo && c.file === file) ? 0 : 1);
        });
      ' "$REPO" "$WORKFLOW"; then
    echo "Already trusted; skipping."
    continue
  fi
  echo "+ npm trust github $pkg --repo $REPO --file $WORKFLOW --allow-publish --yes"
  npm trust github "$pkg" --repo "$REPO" --file "$WORKFLOW" --allow-publish --yes --registry="$REGISTRY"
done

echo
echo "Done. Release with:  gh workflow run $WORKFLOW -R $REPO"
