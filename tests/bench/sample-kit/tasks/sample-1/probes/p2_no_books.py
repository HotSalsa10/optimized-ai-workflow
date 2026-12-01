"""P2: --version works where there are no books."""
import os, subprocess, sys, tempfile
tree = sys.argv[1]
env = dict(os.environ, HC_BOOKS=os.path.join(tempfile.mkdtemp(), "none"))
r = subprocess.run([sys.executable, "-m", "hcbooks", "--version"], cwd=tree, env=env, capture_output=True, text=True, timeout=60)
sys.exit(0 if r.returncode == 0 and "0.4.2" in r.stdout else 1)
