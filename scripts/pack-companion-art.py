"""Generate offline 2D references in build/companion-2d-reference with Node and Playwright."""
import subprocess
from pathlib import Path


if __name__ == "__main__":
    subprocess.run(["node", str(Path(__file__).with_name("bake-ponytail.cjs"))], check=True)
