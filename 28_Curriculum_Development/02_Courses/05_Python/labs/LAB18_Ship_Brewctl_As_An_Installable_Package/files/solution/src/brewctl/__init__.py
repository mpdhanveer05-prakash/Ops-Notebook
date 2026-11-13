"""brewctl: command-line operations tool for Brewbase."""

from importlib.metadata import PackageNotFoundError, version

try:
    __version__ = version("brewctl")  # read from the installed package's metadata
except PackageNotFoundError:  # running from a source tree that was never installed
    __version__ = "0.0.0+unknown"
