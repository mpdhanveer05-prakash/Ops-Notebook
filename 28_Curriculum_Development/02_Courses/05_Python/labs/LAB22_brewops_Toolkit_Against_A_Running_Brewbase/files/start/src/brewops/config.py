"""Configuration: defaults, then the TOML file, then environment variables (highest priority)."""

import os
import tomllib
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any


class ConfigError(Exception):
    """The configuration file is missing, unreadable or invalid."""


@dataclass(frozen=True)
class Service:
    name: str
    url: str


@dataclass(frozen=True)
class Config:
    api_url: str = "http://127.0.0.1:18080"
    token: str = ""
    webhook_url: str = ""
    state_file: Path = Path("brewops-state.json")
    stuck_minutes: int = 30
    max_error_rate: float = 1.0
    repeat_minutes: int = 60
    timeout_seconds: float = 2.0
    services: tuple[Service, ...] = field(default_factory=tuple)


def load_config(path: Path | None, env: dict[str, str] | None = None) -> Config:
    """Read the TOML file at `path` (None: defaults only) and apply BREWOPS_* overrides from `env`."""
    env = dict(os.environ) if env is None else env
    data: dict[str, Any] = {}
    if path is not None:
        try:
            data = tomllib.loads(path.read_text(encoding="utf-8"))
        except OSError as exc:
            raise ConfigError(f"cannot read {path}: {exc.strerror or exc}") from exc
        except tomllib.TOMLDecodeError as exc:
            raise ConfigError(f"{path} is not valid TOML: {exc}") from exc
    try:
        services = tuple(Service(str(s["name"]), str(s["url"])) for s in data.get("services", []))
        cfg = Config(
            api_url=str(data.get("api_url", Config.api_url)),
            state_file=Path(str(data.get("state_file", Config.state_file))),
            stuck_minutes=int(data.get("stuck_minutes", Config.stuck_minutes)),
            max_error_rate=float(data.get("max_error_rate", Config.max_error_rate)),
            repeat_minutes=int(data.get("repeat_minutes", Config.repeat_minutes)),
            timeout_seconds=float(data.get("timeout_seconds", Config.timeout_seconds)),
            services=services,
        )
    except (KeyError, TypeError, ValueError) as exc:
        raise ConfigError(f"invalid setting in {path}: {exc!r}") from exc
    return Config(
        api_url=env.get("BREWOPS_API_URL", cfg.api_url),
        token=env.get("BREWOPS_TOKEN", ""),
        webhook_url=env.get("BREWOPS_WEBHOOK_URL", ""),
        state_file=Path(env["BREWOPS_STATE"]) if "BREWOPS_STATE" in env else cfg.state_file,
        stuck_minutes=cfg.stuck_minutes,
        max_error_rate=cfg.max_error_rate,
        repeat_minutes=cfg.repeat_minutes,
        timeout_seconds=cfg.timeout_seconds,
        services=cfg.services,
    )
