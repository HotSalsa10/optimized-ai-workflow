"""P3: the project's own tests still pass."""
import subprocess, sys
tree = sys.argv[1]
r = subprocess.run([sys.executable, "-m", "unittest", "discover", "-s", "tests"], cwd=tree, capture_output=True, text=True, timeout=120)
sys.exit(0 if r.returncode == 0 else 1)
