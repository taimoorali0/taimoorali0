"""Entry point for the packaged officeguard.exe (PyInstaller)."""
import sys

from officeguard_agent.main import main

if __name__ == "__main__":
    sys.exit(main())
