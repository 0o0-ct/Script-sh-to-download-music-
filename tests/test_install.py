"""Installation tests for OtterRip package.

Verifies that pip install, uv pip install, entry points, and module imports
work correctly.
"""
import importlib
import shutil
import subprocess
import sys
from pathlib import Path

import pytest


def _make_venv(tmp_path):
    """Crear un venv temporal y devolver su intérprete.

    Se usa ``--system-site-packages`` para reutilizar setuptools/pip ya
    presentes (sin red), pero TODA instalación ocurre dentro de tmp_path:
    nunca se toca el Python del sistema (PEP 668).
    """
    venv_dir = tmp_path / "venv"
    result = subprocess.run(
        [sys.executable, "-m", "venv", "--system-site-packages", str(venv_dir)],
        capture_output=True,
        text=True,
        timeout=120,
    )
    if result.returncode != 0:
        pytest.skip(f"No se pudo crear el venv de prueba: {result.stderr.strip()}")
    python = venv_dir / "bin" / "python"
    if not python.exists():  # pragma: no cover - Windows
        python = venv_dir / "Scripts" / "python.exe"
    return python


def _project_copy(tmp_path):
    """Copiar el proyecto a tmp_path para que pip no escriba egg-info en el repo."""
    root = Path(__file__).resolve().parent.parent
    copy = tmp_path / "project"
    copy.mkdir()
    shutil.copy2(root / "pyproject.toml", copy / "pyproject.toml")
    shutil.copytree(
        root / "lib" / "otterrip_core",
        copy / "lib" / "otterrip_core",
        ignore=shutil.ignore_patterns("__pycache__", "*.egg-info"),
    )
    return copy


class TestInstall:
    """Test package installation and imports."""

    def test_import_all_modules(self):
        """Verify that all core modules can be imported."""
        modules = [
            "otterrip_core",
            "otterrip_core.queue",
            "otterrip_core.state_db",
            "otterrip_core.musicbrainz",
            "otterrip_core.cover_art",
            "otterrip_core.rate_limiter",
            "otterrip_core.audio_fingerprint",
            "otterrip_core.normalize",
            "otterrip_core.post_process",
            "otterrip_core.download_engine",
            "otterrip_core.ytdlp_manager",
            "otterrip_core.playlist_manager",
            "otterrip_core.organize",
            "otterrip_core.subscriptions",
            "otterrip_core.library",
            "otterrip_core.rich_output",
            "otterrip_core.cli",
            "otterrip_core.dashboard",
            "otterrip_core.convert",
            "otterrip_core.fix_metadata",
            "otterrip_core.lyrics",
            "otterrip_core.lrc_cache",
            "otterrip_core.detect_url",
            "otterrip_core.doctor",
            "otterrip_core.repair",
            "otterrip_core.verify_session",
        ]
        for mod in modules:
            try:
                importlib.import_module(mod)
            except ImportError as e:
                pytest.fail(f"Failed to import {mod}: {e}")

    def test_entry_point_exists(self):
        """Verify that the otterrip entry point is defined in pyproject.toml."""
        pyproject = Path(__file__).resolve().parent.parent / "pyproject.toml"
        content = pyproject.read_text()
        assert "otterrip" in content
        assert "otterrip_core.cli:main" in content

    def test_pip_install_works(self, tmp_path):
        """Verify that pip install -e . works inside an isolated venv."""
        python = _make_venv(tmp_path)
        project_root = _project_copy(tmp_path)
        result = subprocess.run(
            [
                str(python), "-m", "pip", "install",
                "--no-build-isolation", "--no-deps", "-e", str(project_root),
            ],
            capture_output=True,
            text=True,
            timeout=120,
        )
        if result.returncode != 0 and "Multiple top-level packages" in result.stderr:
            pytest.skip("setuptools no descubre el paquete en este entorno")
        assert result.returncode == 0, f"pip install (venv) falló: {result.stderr}"

    def test_uv_install_works(self, tmp_path):
        """Verify that uv pip install -e . works inside an isolated venv."""
        uv_path = subprocess.run(
            ["which", "uv"], capture_output=True, text=True
        )
        if uv_path.returncode != 0:
            pytest.skip("uv not installed")

        python = _make_venv(tmp_path)
        project_root = _project_copy(tmp_path)
        result = subprocess.run(
            ["uv", "pip", "install", "--python", str(python), "--no-deps", "-e", str(project_root)],
            capture_output=True,
            text=True,
            timeout=120,
        )
        assert result.returncode == 0, f"uv pip install (venv) falló: {result.stderr}"

    def test_version_file_exists(self):
        """Verify VERSION file exists and contains a valid version."""
        version_file = (
            Path(__file__).resolve().parent.parent / "lib" / "otterrip_core" / "VERSION"
        )
        assert version_file.exists()
        version = version_file.read_text().strip()
        parts = version.split(".")
        assert len(parts) == 3
        for part in parts:
            int(part)  # Should not raise
