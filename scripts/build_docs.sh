#!/usr/bin/env bash
# Build Sphinx HTML for ROS 2 distributions. Each distro uses the matching
# *.repos file (branch pins per subrepository) and writes to _build/html/<distro>/.
#
# Distributions are split into two groups:
#   current  — actively supported (Jazzy, Lyrical, Rolling)
#   eol      — end of life, still published (Kilted)
#
# With no arguments, both groups are built and version-less pages at the HTML
# root redirect to DOCUMENTATION_ROOT_REDIRECT (default: rolling).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SUBREPOS=(
  doc/ur_client_library
  doc/ur_description
  doc/ur_robot_driver
  doc/ur_simulation_gz
  doc/ur_tutorials
  doc/ur_rtde_ros2_publisher
)

# humble.repos exists, but Humble documentation is not published.
CURRENT_DISTROS=(jazzy lyrical rolling)
EOL_DISTROS=(kilted)
REDIRECT_TARGET="${DOCUMENTATION_ROOT_REDIRECT:-rolling}"

usage() {
  cat <<EOF
Usage: scripts/build_docs.sh [current|eol|<distro>...] [--redirects]

  (no args)    Build current and EOL distributions, then write version-less
               redirects to ${REDIRECT_TARGET}.
  current      Build current distributions: ${CURRENT_DISTROS[*]}
  eol          Build end-of-life distributions: ${EOL_DISTROS[*]}
  <distro>     Build one distribution that has a <distro>.repos file.
  --redirects  Write version-less HTML redirects to ${REDIRECT_TARGET}.
               Alone, only the redirects are written (the target build must
               already exist under _build/html/${REDIRECT_TARGET}).
EOF
}

# Relative URL from _build/html/<relpath> to _build/html/<target>/<relpath>
redirect_url_to_versioned() {
  local versionless_relpath="$1"
  local target="$2"
  local dir
  dir="$(dirname "$versionless_relpath")"
  local up=""
  while [[ "$dir" != "." ]]; do
    up="../${up}"
    dir="$(dirname "$dir")"
  done
  printf '%s' "${up}${target}/${versionless_relpath}"
}

clean_subrepos() {
  rm -rf "${SUBREPOS[@]}"
}

build_one() {
  local distro="$1"
  if [[ ! -f "${distro}.repos" ]]; then
    echo "error: no ${distro}.repos for distribution '${distro}'" >&2
    exit 1
  fi
  export ROS_DISTRO="$distro"
  echo -e "\n\n====== Building documentation for ROS 2 distro: ${distro} ======\n"
  clean_subrepos
  mkdir -p doc
  vcs import --input "${distro}.repos" doc
  sphinx-build \
    -d "${ROOT}/_build/doctrees/${distro}" \
    -b html . "${ROOT}/_build/html/${distro}"
}

# Place a version-less HTML stub for each page in <target>/ so that
# /path/to/page.html redirects to /<target>/path/to/page.html (GitHub Pages).
write_versionless_redirects() {
  local target="$1"
  local src="${ROOT}/_build/html/${target}"
  if [[ ! -d "$src" ]]; then
    echo "write_versionless_redirects: missing ${src}" >&2
    return 1
  fi
  while IFS= read -r -d '' f; do
    local relpath="${f#"${src}/"}"
    local dest="${ROOT}/_build/html/${relpath}"
    mkdir -p "$(dirname "$dest")"
    local url
    url="$(redirect_url_to_versioned "$relpath" "$target")"
    cat > "$dest" <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta http-equiv="refresh" content="0; url=${url}">
  <link rel="canonical" href="${url}">
  <title>Universal Robots ROS 2 Driver Documentation</title>
</head>
<body>
  <p><a href="${url}">Continue to ${target} documentation</a>.</p>
</body>
</html>
EOF
  done < <(find "$src" -name '*.html' -print0)
}

write_redirects=false
distros=()

if [[ $# -eq 0 ]]; then
  distros=("${CURRENT_DISTROS[@]}" "${EOL_DISTROS[@]}")
  write_redirects=true
else
  for arg in "$@"; do
    case "$arg" in
      -h|--help)
        usage
        exit 0
        ;;
      --redirects)
        write_redirects=true
        ;;
      current)
        distros+=("${CURRENT_DISTROS[@]}")
        ;;
      eol)
        distros+=("${EOL_DISTROS[@]}")
        ;;
      *)
        distros+=("$arg")
        ;;
    esac
  done
fi

if [[ ${#distros[@]} -gt 0 ]]; then
  for d in "${distros[@]}"; do
    build_one "$d"
  done
fi

if [[ "$write_redirects" == true ]]; then
  write_versionless_redirects "$REDIRECT_TARGET"
fi
