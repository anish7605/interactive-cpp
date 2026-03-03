#!/usr/bin/env bash
# =============================================================================
# github-create-push.sh
# Creates a GitHub repo for the current directory and pushes it.
# Uses only 'git' and 'curl' — no 'gh' CLI required.
#
# Usage:
#   ./github-create-push.sh [repo-name] [options]
#
# Options:
#   --private       Make the repo private (default: public)
#   --description   Repo description (quoted string)
#   --branch        Default branch name (default: main)
#
# Examples:
#   ./github-create-push.sh
#   ./github-create-push.sh my-project --private
#   ./github-create-push.sh my-project --private --description "My cool project"
#   ./github-create-push.sh my-project --branch master
#
# Requirements:
#   - GITHUB_TOKEN env var set (Personal Access Token with 'repo' scope)
#   - GITHUB_USER env var set (your GitHub username), OR it will be fetched
# =============================================================================

set -euo pipefail

# ── Defaults ──────────────────────────────────────────────────────────────────
REPO_NAME="${1:-$(basename "$PWD")}"
PRIVATE="false"
DESCRIPTION=""
BRANCH="main"

# ── Argument parsing ───────────────────────────────────────────────────────────
shift || true
while [[ $# -gt 0 ]]; do
  case "$1" in
    --private)       PRIVATE="true"; shift ;;
    --description)   DESCRIPTION="$2"; shift 2 ;;
    --branch)        BRANCH="$2"; shift 2 ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

# ── Validate token ─────────────────────────────────────────────────────────────
if [[ -z "${GITHUB_TOKEN:-}" ]]; then
  echo "Error: GITHUB_TOKEN is not set."
  echo "Create a token at https://github.com/settings/tokens (needs 'repo' scope)"
  echo "Then run: export GITHUB_TOKEN=your_token_here"
  exit 1
fi

# ── Resolve GitHub username ────────────────────────────────────────────────────
if [[ -z "${GITHUB_USER:-}" ]]; then
  echo "Fetching GitHub username..."
  GITHUB_USER=$(curl -sf \
    -H "Authorization: token $GITHUB_TOKEN" \
    -H "Accept: application/vnd.github+json" \
    https://api.github.com/user | grep '"login"' | head -1 | cut -d'"' -f4)

  if [[ -z "$GITHUB_USER" ]]; then
    echo "Error: Could not determine GitHub username. Set GITHUB_USER manually."
    exit 1
  fi
fi

echo "======================================"
echo "  Repo name : $REPO_NAME"
echo "  Owner     : $GITHUB_USER"
echo "  Private   : $PRIVATE"
echo "  Branch    : $BRANCH"
[[ -n "$DESCRIPTION" ]] && echo "  Desc      : $DESCRIPTION"
echo "======================================"

# ── Create repo via GitHub API ─────────────────────────────────────────────────
echo ""
echo "Creating GitHub repository..."

API_RESPONSE=$(curl -sf \
  -X POST \
  -H "Authorization: token $GITHUB_TOKEN" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/user/repos \
  -d "{
    \"name\": \"$REPO_NAME\",
    \"description\": \"$DESCRIPTION\",
    \"private\": $PRIVATE,
    \"auto_init\": false
  }")

REPO_URL=$(echo "$API_RESPONSE" | grep '"clone_url"' | head -1 | cut -d'"' -f4)
REPO_HTML=$(echo "$API_RESPONSE" | grep '"html_url"' | head -1 | cut -d'"' -f4)

if [[ -z "$REPO_URL" ]]; then
  echo "Error: Failed to create repository. Response:"
  echo "$API_RESPONSE"
  exit 1
fi

echo "Repository created: $REPO_HTML"

# ── Init local repo if needed ──────────────────────────────────────────────────
if [[ ! -d ".git" ]]; then
  echo ""
  echo "Initialising local git repository..."
  git init
  git checkout -b "$BRANCH" 2>/dev/null || true
fi

# ── Stage and commit if there are uncommitted files ────────────────────────────
if [[ -n "$(git status --porcelain)" ]]; then
  echo ""
  echo "Staging and committing all files..."
  git add -A
  git commit -m "Initial commit"
fi

# ── Make sure we're on the right branch ───────────────────────────────────────
CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")
if [[ "$CURRENT_BRANCH" != "$BRANCH" ]]; then
  echo ""
  echo "Switching to branch '$BRANCH'..."
  git checkout -b "$BRANCH" 2>/dev/null || git checkout "$BRANCH"
fi

# ── Add remote and push ────────────────────────────────────────────────────────
echo ""
if git remote get-url origin &>/dev/null; then
  echo "Remote 'origin' already exists, updating to new repo URL..."
  git remote set-url origin "$REPO_URL"
else
  echo "Adding remote 'origin'..."
  git remote add origin "$REPO_URL"
fi

echo "Pushing to GitHub..."
git push -u origin "$BRANCH"

echo ""
echo "======================================"
echo "  Done! Repo live at:"
echo "  $REPO_HTML"
echo "======================================"
