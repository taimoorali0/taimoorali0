import os
import sys
import tempfile
from pathlib import Path

os.environ["OFFICEGUARD_HOME"] = tempfile.mkdtemp(prefix="og-agent-")
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
