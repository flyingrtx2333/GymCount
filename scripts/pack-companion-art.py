"""Rebuild the companion assets with the local Node, Playwright and Chromium install."""
import subprocess
from pathlib import Path


if __name__ == "__main__":
    subprocess.run(["node", str(Path(__file__).with_name("bake-ponytail.cjs"))], check=True)
