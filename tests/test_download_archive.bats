#!/usr/bin/env bats

setup() {
    SCRIPT_UNDER_TEST="$BATS_TEST_DIRNAME/../Down-Linux-music_v7.sh"
    export HOME="$BATS_TEST_TMPDIR/home"
    export OTTERRIP_CONFIG_DIR="$BATS_TEST_TMPDIR/config"
    export OTTERRIP_DATA_DIR="$BATS_TEST_TMPDIR/data"
    export OTTERRIP_STATE_DIR="$BATS_TEST_TMPDIR/state"
    export OTTERRIP_CACHE_DIR="$BATS_TEST_TMPDIR/cache"
    mkdir -p "$HOME" "$OTTERRIP_CONFIG_DIR" "$OTTERRIP_DATA_DIR" \
        "$OTTERRIP_STATE_DIR" "$OTTERRIP_CACHE_DIR"

    # shellcheck source=/dev/null
    source "$SCRIPT_UNDER_TEST"
    set -eET +u
    set +o pipefail
    trap "bats_teardown_trap as-exit-trap" EXIT
    trap bats_interrupt_trap INT
    trap - TERM HUP
}

@test "limpia historial sin audio para que el tema pueda descargarse otra vez" {
    local dest="$BATS_TEST_TMPDIR/dest"
    mkdir -p "$dest/álbum"
    printf 'youtube stale-id\n' > "$dest/.otterrip_archive"

    output="$(reset_stale_download_archive "$dest")"

    [ ! -s "$dest/.otterrip_archive" ]
    [[ "$output" == *"no contiene audio"* ]]
}

@test "conserva el historial cuando existe audio en una subcarpeta" {
    local dest="$BATS_TEST_TMPDIR/dest"
    mkdir -p "$dest/álbum"
    printf 'youtube existing-id\n' > "$dest/.otterrip_archive"
    : > "$dest/álbum/canción.mp3"

    output="$(reset_stale_download_archive "$dest")"

    grep -qx 'youtube existing-id' "$dest/.otterrip_archive"
    [ -z "$output" ]
}

@test "no cambia el historial durante una simulación" {
    local dest="$BATS_TEST_TMPDIR/dest"
    mkdir -p "$dest"
    printf 'youtube stale-id\n' > "$dest/.otterrip_archive"
    export DRY_RUN=true
    check_disk_space() { return 0; }
    acquire_dest_lock() { return 0; }
    clean_stale_temp() { return 0; }
    build_common_flags() { return 0; }
    dump_state() { return 0; }

    _download_job_body 'https://youtu.be/example' song 1 "$dest"

    grep -qx 'youtube stale-id' "$dest/.otterrip_archive"
}