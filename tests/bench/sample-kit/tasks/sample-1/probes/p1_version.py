"""P1: --version prints the name and version, and exits 0."""
import os, subprocess, sys
tree = sys.argv[1]
r = subprocess.run([sys.executable, "-m", "hcbooks", "--version"], cwd=tree, capture_output=True, text=True, timeout=60)
sys.exit(0 if r.returncode == 0 and r.stdout.strip() == "hcbooks 0.4.2" else 1)
