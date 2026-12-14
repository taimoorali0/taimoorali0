import logging
from logging.handlers import RotatingFileHandler

from .config import data_dir


def setup(name: str = "agent", verbose: bool = False) -> logging.Logger:
    d = data_dir() / "logs"
    d.mkdir(parents=True, exist_ok=True)
    root = logging.getLogger()
    root.setLevel(logging.DEBUG if verbose else logging.INFO)
    fmt = logging.Formatter("%(asctime)s %(levelname)s %(threadName)s %(name)s: %(message)s")
    fh = RotatingFileHandler(d / f"{name}.log", maxBytes=2_000_000, backupCount=3, encoding="utf-8")
    fh.setFormatter(fmt)
    root.addHandler(fh)
    import sys
    if sys.stderr:  # no console in the packaged .exe
        sh = logging.StreamHandler()
        sh.setFormatter(fmt)
        root.addHandler(sh)
    return logging.getLogger("officeguard")
