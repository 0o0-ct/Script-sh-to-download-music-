#!/bin/bash
# build_backend.sh — Build OtterRip backend TAR package with SHA-256
#
# Usage: ./build_backend.sh            (construye; lo hace el usuario al publicar)
#        ./build_backend.sh --check    (solo compara el TAR con lib/ + requirements.txt)
#
# This script:
# 1. Reads the version from lib/otterrip_core/VERSION
# 2. Updates REQUIRED_FILES with all .py modules
# 3. Creates a deterministic packages/otterrip-backend-v{version}.tar.gz
# 4. Calculates SHA-256 and updates Down-Linux-music_v7.sh
# 5. Verifies TAR integrity
#
# --check NO escribe nada: informa de archivos ausentes, sobrantes o distintos.

set -euo pipefail

MODE="${1:-build}"
case "$MODE" in
    build) ;;
    --check|-c) ;;
    --help|-h)
        echo "Uso: $0 [build|--check]"
        echo "  build   : construye el TAR determinista y actualiza SHA-256 (solo el usuario)."
        echo "  --check : solo informa de diferencias; no modifica ningún archivo."
        exit 0
        ;;
    *)
        echo "ERROR: opción desconocida: $MODE (usa build o --check)" >&2
        exit 2
        ;;
esac

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CORE_DIR="$SCRIPT_DIR/lib/otterrip_core"
VERSION_FILE="$CORE_DIR/VERSION"
REQUIRED_FILES="$CORE_DIR/REQUIRED_FILES"
PACKAGES_DIR="$SCRIPT_DIR/packages"
BASH_SCRIPT="$SCRIPT_DIR/Down-Linux-music_v7.sh"
POWERSHELL_SCRIPT="$SCRIPT_DIR/OtterSplash.ps1"
PYPROJECT_FILE="$SCRIPT_DIR/pyproject.toml"

# Archivos fuente que debe contener el paquete (rutas relativas a la raíz).
# Se excluyen cachés y egg-info para que el TAR sea reproducible.
source_files() {
    (
        find "$SCRIPT_DIR/lib" -type f \
            -not -path '*/__pycache__/*' \
            -not -path '*/*.egg-info/*' \
            -not -name '*.pyc' \
            -printf 'lib/%P\n'
        printf '%s\n' 'requirements.txt'
    ) | LC_ALL=C sort
}

source_digests() {
    local rel=""
    while IFS= read -r rel; do
        [[ -f "$SCRIPT_DIR/$rel" ]] || continue
        printf '%s\t%s\n' "$(sha256sum "$SCRIPT_DIR/$rel" | awk '{print $1}')" "$rel"
    done < <(source_files)
}

# Digests del TAR sin extraerlo: se lee cada entrada con tar -xO.
archive_digests() {
    local tar_path="$1" entry="" digest=""
    while IFS= read -r entry; do
        [[ "$entry" == */ ]] && continue
        case "$entry" in
            /*|*'..'*)
                echo "AVISO: entrada insegura en el TAR: $entry" >&2
                continue
                ;;
        esac
        digest="$(tar -xOzf "$tar_path" "$entry" 2>/dev/null | sha256sum | awk '{print $1}' || true)"
        printf '%s\t%s\n' "$digest" "$entry"
    done < <(tar -tzf "$tar_path" | LC_ALL=C sort)
}

# Compara el TAR publicado con el estado actual. No modifica nada.
check_backend_package() {
    local tar_path="$PACKAGES_DIR/otterrip-backend-v${VERSION}.tar.gz"
    local tmpdir=""
    if [[ ! -f "$tar_path" ]]; then
        echo "ERROR: no existe $tar_path"
        return 1
    fi
    tmpdir="$(mktemp -d)"
    trap 'rm -rf -- "$tmpdir"' RETURN
    source_digests | LC_ALL=C sort -t $'\t' -k2 >"$tmpdir/source"
    archive_digests "$tar_path" | LC_ALL=C sort -t $'\t' -k2 >"$tmpdir/archive"
    local rc=0
    set +e
    awk -F '\t' '
        FNR == NR { src[$2] = $1; next }
        { arc[$2] = $1 }
        END {
            for (p in src) {
                if (!(p in arc)) { print "FALTA en el TAR: " p; n++ }
            }
            for (p in arc) {
                if (!(p in src)) { print "SOBRA en el TAR: " p; n++ }
                else if (src[p] != arc[p]) { print "DIFERENTE: " p; n++ }
            }
            if (n == 0) print "OK: el TAR coincide con lib/ + requirements.txt"
            else print "AVISO: " n " diferencia(s): el TAR está desactualizado."
            exit(n == 0 ? 0 : 1)
        }
    ' "$tmpdir/source" "$tmpdir/archive" | LC_ALL=C sort
    rc="${PIPESTATUS[0]}"
    set -e
    rm -rf -- "$tmpdir"
    trap - RETURN
    return "$rc"
}

# Read version
if [[ ! -f "$VERSION_FILE" ]]; then
    echo "ERROR: VERSION file not found at $VERSION_FILE"
    exit 1
fi
VERSION=$(cat "$VERSION_FILE" | tr -d '[:space:]')

if [[ "$MODE" == "--check" || "$MODE" == "-c" ]]; then
    echo "Comprobando packages/otterrip-backend-v${VERSION}.tar.gz (solo lectura)..."
    if check_backend_package; then exit 0; else exit 1; fi
fi

echo "Building OtterRip backend v${VERSION}..."

# Update REQUIRED_FILES with all .py files
echo "Updating REQUIRED_FILES..."
# Un único find recursivo + sort -u evita duplicar adapters/*.py.
find "$CORE_DIR" -type f -name '*.py' -not -path '*/__pycache__/*' \
    -printf '%P\n' | LC_ALL=C sort -u > "$REQUIRED_FILES"

echo "REQUIRED_FILES updated with $(wc -l < "$REQUIRED_FILES") files."

# Create packages directory
mkdir -p "$PACKAGES_DIR"

# Create TAR archive
TAR_NAME="otterrip-backend-v${VERSION}.tar.gz"
TAR_PATH="$PACKAGES_DIR/$TAR_NAME"

echo "Creating $TAR_NAME..."
# TAR determinista (mismo contenido → mismo SHA-256), sin cachés ni egg-info.
tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner \
    --exclude='__pycache__' --exclude='*.egg-info' --exclude='*.pyc' \
    -cf - -C "$SCRIPT_DIR" lib requirements.txt | gzip -n > "$TAR_PATH"

# Calculate SHA-256
SHA256=$(sha256sum "$TAR_PATH" | awk '{print $1}')
echo "SHA-256: $SHA256"

# Update bash script with new SHA-256 and version
if [[ -f "$BASH_SCRIPT" ]]; then
    echo "Updating $BASH_SCRIPT..."
    # Update OTTERRIP_VERSION
    sed -i "s/^OTTERRIP_VERSION=.*/OTTERRIP_VERSION=\"${VERSION}\"/" "$BASH_SCRIPT"
    # Update BACKEND_SHA256
    if grep -q '^BACKEND_SHA256=' "$BASH_SCRIPT"; then
        sed -i "s/^BACKEND_SHA256=.*/BACKEND_SHA256=\"${SHA256}\"/" "$BASH_SCRIPT"
    else
        # Add BACKEND_SHA256 after OTTERRIP_VERSION
        sed -i "/^OTTERRIP_VERSION=/a BACKEND_SHA256=\"${SHA256}\"" "$BASH_SCRIPT"
    fi
    echo "Bash script updated."
else
    echo "WARNING: $BASH_SCRIPT not found, skipping update."
fi

# Keep the other version declarations in sync with the backend source.
if [[ -f "$POWERSHELL_SCRIPT" ]]; then
    sed -i \
        -e "0,/\$script:OTTERRIP_VERSION = '[^']*'/s//\$script:OTTERRIP_VERSION = '${VERSION}'/" \
        -e "s/v[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*— Windows/v${VERSION}— Windows/" \
        -e "s/v[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]* — Iniciando/v${VERSION} — Iniciando/" \
        "$POWERSHELL_SCRIPT"
    sed -i "s/OTTER SPLASH v[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*/OTTER SPLASH v${VERSION}/g" "$POWERSHELL_SCRIPT"
    sed -i "s/OtterSplash v[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]* - Diagnostico/OtterSplash v${VERSION} - Diagnostico/g" "$POWERSHELL_SCRIPT"
    echo "Windows launcher updated."
fi

if [[ -f "$PYPROJECT_FILE" ]]; then
    sed -i "s/^version = \"[^\"]*\"/version = \"${VERSION}\"/" "$PYPROJECT_FILE"
    echo "pyproject.toml updated."
fi

# Verify TAR integrity
echo "Verifying TAR integrity..."
tar -tzf "$TAR_PATH" > /dev/null
echo "TAR integrity verified."

# Generate release notes from git log (if git is available)
if command -v git &> /dev/null; then
    echo ""
    echo "=== Release Notes for v${VERSION} ==="
    cd "$SCRIPT_DIR"
    # Try to find the previous tag
    PREV_TAG=$(git describe --tags --abbrev=0 2>/dev/null || echo "")
    if [[ -n "$PREV_TAG" && "$PREV_TAG" != "v${VERSION}" ]]; then
        git log "${PREV_TAG}..HEAD" --oneline --no-merges 2>/dev/null || echo "No changes found."
    else
        git log --oneline -20 2>/dev/null || echo "Git log unavailable."
    fi
fi

echo ""
echo "Build complete: $TAR_PATH"
echo "SHA-256: $SHA256"
echo "Version: $VERSION"
