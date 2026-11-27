#!/usr/bin/env bash
# Download and extract the third-party packages listed in ThirdParty.txt (Linux/macOS/Git Bash).
#
# Usage: ./update_3rd.sh [--target <OS>-<ARCH>] [--force]
#
#   --target <OS>-<ARCH>   Section of ThirdParty.txt to use, e.g. Linux-AMD64, MacOS-ARM64.
#                          Default: detected from this machine.
#   --force                Download and extract again even if a package is already installed.
#
# ThirdParty.txt format:
#   [ <OS> - <ARCH> ]      OS = Windows | Linux | MacOS, ARCH = AMD64 | ARM64 (case and spaces ignored)
#   <url-or-path>          one zip per line, extracted as-is into ThirdParty/
#   # comment

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST="$ROOT_DIR/ThirdParty.txt"
OUT_DIR="$ROOT_DIR/ThirdParty"
DOWNLOAD_DIR="$OUT_DIR/.downloads"
MARKER_DIR="$OUT_DIR/.installed"

TARGET=""
FORCE=0

usage() {
    sed -n '2,13s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"
}

die() {
    echo "[ERROR] $*" >&2
    exit 1
}

# "[ Linux - AMD64 ]" / "Linux-AMD64" -> "linux-amd64"
normalize() {
    local s="${1//[[:space:]]/}"
    s="${s#\[}"
    s="${s%\]}"
    printf '%s' "$s" | tr '[:upper:]' '[:lower:]'
}

detect_target() {
    local os arch
    case "$(uname -s)" in
        Linux*)               os=linux ;;
        Darwin*)              os=macos ;;
        MINGW*|MSYS*|CYGWIN*) os=windows ;;
        *) return 1 ;;
    esac
    case "$(uname -m)" in
        x86_64|amd64)  arch=amd64 ;;
        aarch64|arm64) arch=arm64 ;;
        *) return 1 ;;
    esac
    echo "$os-$arch"
}

# File name of a URL or path, without query string / fragment.
zip_name_of() {
    local s="${1%%[?#]*}"
    s="${s##*/}"
    printf '%s' "${s##*\\}"
}

# fetch <url-or-path> <dest-file>
fetch() {
    local src="$1" dest="$2"
    if [[ "$src" == *://* ]]; then
        if command -v curl >/dev/null 2>&1; then
            local progress=(--progress-bar)
            [[ -t 2 ]] || progress=(-sS)   # no progress bar in logs
            curl -fL --retry 3 "${progress[@]}" -o "$dest" "$src"
        elif command -v wget >/dev/null 2>&1; then
            wget -O "$dest" "$src"
        else
            die "curl or wget is required to download $src"
        fi
    else
        case "$src" in
            /*|[A-Za-z]:*) ;;                 # absolute path (or Windows drive in Git Bash)
            *) src="$ROOT_DIR/$src" ;;        # relative to ThirdParty.txt
        esac
        cp "$src" "$dest"
    fi
}

# extract <zip> <dest-dir>
extract() {
    if command -v unzip >/dev/null 2>&1; then
        unzip -q -o "$1" -d "$2"
    elif command -v python3 >/dev/null 2>&1; then
        python3 -m zipfile -e "$1" "$2"
    else
        die "unzip or python3 is required to extract $1"
    fi
}

# install_package <url-or-path>
install_package() {
    local src="$1"
    local name
    name="$(zip_name_of "$src")"
    local zip="$DOWNLOAD_DIR/$name"
    local marker="$MARKER_DIR/$name"

    # The marker stores the source, so a changed URL with the same file name is installed again.
    if [[ $FORCE -eq 0 && -f "$marker" && "$(cat "$marker")" == "$src" ]]; then
        echo "--- $name: already installed, skipped"
        return 0
    fi

    rm -f "$zip.part"
    echo "--- $name: fetching $src"
    if ! fetch "$src" "$zip.part"; then
        rm -f "$zip.part"
        die "$name: failed to fetch $src"
    fi
    mv -f "$zip.part" "$zip"

    echo "--- $name: extracting into $OUT_DIR"
    extract "$zip" "$OUT_DIR" || die "$name: failed to extract $zip"

    printf '%s\n' "$src" > "$marker"
    rm -f "$zip"
    echo "--- $name: done"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --target)
            [[ $# -ge 2 && -n "$2" ]] || die "Missing value for --target."
            TARGET="$2"
            shift 2
            ;;
        --force)
            FORCE=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            usage >&2
            die "Unknown argument: $1"
            ;;
    esac
done

[[ -f "$MANIFEST" ]] || die "Not found: $MANIFEST"

if [[ -z "$TARGET" ]]; then
    TARGET="$(detect_target)" || die "Cannot detect target for $(uname -s)-$(uname -m). Use --target <OS>-<ARCH>."
fi
TARGET="$(normalize "$TARGET")"

echo "=== Target:   $TARGET"
echo "=== Manifest: $MANIFEST"
echo "=== Output:   $OUT_DIR"

# Read the manifest first so a malformed line fails before anything is downloaded.
sources=()
section=""
has_target_section=0
line_no=0
while IFS= read -r line || [[ -n "$line" ]]; do
    line_no=$((line_no + 1))
    line="${line%$'\r'}"
    [[ $line_no -eq 1 ]] && line="${line#$'\xEF\xBB\xBF'}"   # UTF-8 BOM
    entry=""
    read -r entry _ <<< "$line" || true

    [[ -z "$entry" || "$entry" == \#* ]] && continue

    if [[ "$entry" == \[* ]]; then
        key="${line//[[:space:]]/}"
        [[ "$key" == \[*\] ]] || die "ThirdParty.txt:$line_no: malformed section '$line'."
        section="$(normalize "$key")"
        [[ "$section" == "$TARGET" ]] && has_target_section=1
        continue
    fi

    [[ "$section" == "$TARGET" ]] || continue

    [[ -n "$(zip_name_of "$entry")" ]] || die "ThirdParty.txt:$line_no: no file name in '$entry'."
    sources+=("$entry")
done < "$MANIFEST"

[[ $has_target_section -eq 1 ]] || echo "[WARN] ThirdParty.txt has no section for $TARGET."

if [[ ${#sources[@]} -eq 0 ]]; then
    echo "[WARN] No packages to install for $TARGET."
    exit 0
fi

mkdir -p "$DOWNLOAD_DIR" "$MARKER_DIR"
for src in "${sources[@]}"; do
    install_package "$src"
done

echo "=== Third-party setup complete: ${#sources[@]} package(s) in $OUT_DIR"

# Packages built for Linux may ship a helper that installs their runtime libraries via apt.
if [[ "$TARGET" == linux-* && "$(uname -s)" == Linux* ]]; then
    for deps in "$OUT_DIR"/*/install_deps.sh; do
        if [[ -f "$deps" ]]; then
            echo "[HINT] Missing runtime libraries? Run: bash \"$deps\""
        fi
    done
fi
