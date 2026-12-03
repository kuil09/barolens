"""Verify Finder coordinates against the actual directory entries on a mounted DMG."""
import sys
from pathlib import Path

from ds_store import DSStore


def verify(mount: Path) -> None:
    apps = [entry.name for entry in mount.iterdir()
            if entry.suffix == ".app" and entry.is_dir() and not entry.is_symlink()]
    if len(apps) != 1:
        raise ValueError("Expected exactly one app directory in the disk image")

    with DSStore.open(str(mount / ".DS_Store"), "r") as store:
        # Use an exact, case-sensitive filename dictionary; do not normalize keys.
        entries = {entry.filename: entry.value for entry in store if entry.code == b"Iloc"}

    expected = {apps[0]: (192, 214), "Applications": (528, 214)}
    for name, location in expected.items():
        if entries.get(name) != location:
            raise ValueError(f"Missing or misplaced installer icon for {name!r}: "
                             f"expected {location}, got {entries.get(name)!r}")
    print("Installer icon positions verified against mounted volume filenames.")


if __name__ == "__main__":
    try:
        verify(Path(sys.argv[1]))
    except (OSError, ValueError) as error:
        sys.exit(str(error))
