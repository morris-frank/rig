#!/usr/bin/env python3
"""text-to-speech — turn a plaintext script, or a multi-voice transcript, into audio.

Written for the `voice-brief` skill (which emits a TTS-clean plaintext script
named `YYYY-MM-DD Title (voice).txt`), but it reads any text file and writes an
audio file next to it.

Four providers, each authenticated by an API key from the environment or a
gitignored `.env`. Gemini also accepts Application Default Credentials, so it
can run with no API key (`gcloud auth application-default login`, a service
account JSON in `GOOGLE_APPLICATION_CREDENTIALS`, or the GCE/Cloud Run
metadata server):

    inworld     INWORLD_API_KEY      https://platform.inworld.ai/api-keys
    gemini      GEMINI_API_KEY or ADC  https://aistudio.google.com/apikey
    elevenlabs  ELEVENLABS_API_KEY   https://elevenlabs.io/app/settings/api-keys
    openrouter  OPENROUTER_API_KEY   https://openrouter.ai/keys

Pipeline:
    1. Read the text and strip what should not be spoken: YAML frontmatter, a
       `# Summary` section ahead of `# Transcript`, headings, `> [!note]`
       callouts, code blocks, `[00:00]` / `[00:31-01:05]` timings, wiki and
       markdown links, emphasis, and `*(laughs)*` stage directions. `--raw`
       turns all of that off.
    2. If it looks like a labelled transcript ("Alice: ...", "**Bob:** ...",
       "**Veran** ..." with no colon, "[Narrator]: ..."), split it into turns
       and give each speaker its own voice; otherwise treat it as one voice.
       Anything before the first speaker is a document header, not speech.
    3. Plan requests: batch turns (providers with native multi-speaker) or one
       per speaker stretch, always under the provider's per-request character
       limit, breaking on paragraph, then sentence, then whitespace, so no
       word is ever cut.
    4. Call the provider, `--jobs` requests at a time; results stay in order.
    5. Join the parts into one file. MP3/Opus/FLAC/PCM concatenate as bytes;
       WAV parts are demuxed and rewritten as a single valid RIFF file.

Multi-voice is native on gemini (up to 2 speakers, one request) and elevenlabs
(text-to-dialogue, up to 10 voices); on inworld and openrouter each turn is a
separate request with that speaker's voice, then stitched.

Dependencies: Python 3 standard library only. No pip install needed.

Usage:
    # single voice — writes "<name>.mp3" next to the input
    text-to-speech "2026-07-20 Market Brief (voice).txt"

    # pick provider / voice / model
    text-to-speech brief.txt -p elevenlabs --voice Rachel
    text-to-speech brief.txt -p gemini --voice Kore --format wav
    text-to-speech brief.txt -p gemini   # no key: uses Application Default Credentials
    text-to-speech brief.txt -p openrouter --model minimax/speech-2.8-hd --voice ...

    # a two-hander, one voice per speaker
    text-to-speech dialogue.txt -p gemini --speaker Alice=Kore --speaker Bob=Puck

    # a vault transcript note: frontmatter, [00:00] timings and markup are dropped
    text-to-speech "2026-07-26 Podcast.md" --speaker Milo=am_michael --speaker Veran=bf_emma

    # what voices can I use?
    text-to-speech --list-voices -p elevenlabs

    # see the plan without calling the API or spending credits
    text-to-speech brief.txt --dry-run
"""

from __future__ import annotations

import argparse
import base64
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import wave
from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass, field
from itertools import groupby
from pathlib import Path

import ui
from ui import die, faint, ok, say, strong, warn

# Our neutral format names -> file extension. Providers map these onto their
# own tokens (see Provider.formats); --provider-format overrides the token but
# not the container, so the extension stays honest.
EXT_BY_FORMAT = {
    "mp3": ".mp3",
    "wav": ".wav",
    "opus": ".opus",
    "flac": ".flac",
    "pcm": ".pcm",
}
# Formats whose parts can be joined into one playable file. WAV is rewritten
# rather than concatenated, and MP3 parts have their per-file ID3 tags removed
# first (see join_audio). FLAC is absent on purpose: each part carries its own
# STREAMINFO, and most decoders would play only the first.
CONCAT_SAFE = {"mp3", "opus", "pcm"}

RETRY_STATUS = {408, 409, 425, 429, 500, 502, 503, 504}


# ── text model ───────────────────────────────────────────────────────────────


@dataclass(frozen=True)
class Turn:
    """One stretch of speech. `speaker` is None for an unlabelled script."""

    speaker: str | None
    text: str

    def cost(self) -> int:
        """Characters this turn contributes to a request."""
        return len(self.text) + (len(self.speaker) + 2 if self.speaker else 0)


@dataclass
class Request:
    """One provider call: one turn (chunked) or a batch of consecutive turns."""

    turns: list[Turn]
    # A native multi-speaker request carries the speaker labels in its payload;
    # a per-turn one sends the text alone.
    native: bool = False

    @property
    def chars(self) -> int:
        return sum(t.cost() if self.native else len(t.text) for t in self.turns)

    def label(self) -> str:
        who = ", ".join(dict.fromkeys(t.speaker for t in self.turns if t.speaker))
        head = self.turns[0].text[:52].replace("\n", " ")
        return f"{who}: {head}..." if who else f"{head}..."


@dataclass
class Job:
    """Everything a provider needs for one run."""

    api_key: str
    model: str
    fmt: str  # neutral name: mp3 | wav | opus | flac | pcm
    fmt_token: str  # provider-specific token
    voice: str  # voice for unlabelled text
    speaker_voices: dict[str, str] = field(default_factory=dict)
    sample_rate: int = 48000
    speaking_rate: float = 1.0

    def voice_for(self, speaker: str | None) -> str:
        if speaker is None:
            return self.voice
        return self.speaker_voices.get(speaker, self.voice)


# ── api keys ─────────────────────────────────────────────────────────────────


def _parse_env_file(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError:
        return values
    for raw in lines:
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        line = line.removeprefix("export ").strip()
        key, _, val = line.partition("=")
        val = val.strip().strip('"').strip("'")
        if val:
            values[key.strip()] = val
    return values


def _env_candidates(input_path: Path | None) -> list[Path]:
    """Where a `.env` may live, nearest context first."""
    roots: list[Path] = [Path.cwd()]
    if input_path:
        roots.append(input_path.expanduser().resolve().parent)
    home = Path.home()
    seen: set[Path] = set()
    candidates: list[Path] = []
    for root in roots:
        for parent in [root, *root.parents]:
            candidates.append(parent / ".env")
    candidates += [home / ".env", home / ".config" / ".env"]
    # The script itself is symlinked out of a dotfiles repo; a .env may sit there.
    here = Path(__file__).resolve()
    candidates += [p / ".env" for p in here.parents]
    unique: list[Path] = []
    for c in candidates:
        if c not in seen:
            seen.add(c)
            unique.append(c)
    return unique


LLM_KEYSTORES = (Path.home() / ".config/llm/keys.json", Path.home() / ".config/io.datasette.llm/keys.json")


def _keystore_lookup(names: tuple[str, ...]) -> str | None:
    """Last resort: the `llm` CLI's keystore, which already holds some of these."""
    for store in LLM_KEYSTORES:
        try:
            keys = json.loads(store.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        if not isinstance(keys, dict):
            continue
        for name in names:
            value = keys.get(name)
            if isinstance(value, str) and value.strip():
                return value.strip()
    return None


def find_api_key(provider: Provider, input_path: Path | None) -> str:
    """Environment wins, then a `.env`, then the `llm` CLI's keystore. Empty if none."""
    for name in provider.env_keys:
        value = os.environ.get(name)
        if value and value.strip():
            return value.strip()
    for env_file in _env_candidates(input_path):
        if not env_file.is_file():
            continue
        values = _parse_env_file(env_file)
        for name in provider.env_keys:
            if values.get(name):
                return values[name]
    stored = _keystore_lookup(provider.keystore_names)
    return stored or ""


def load_api_key(provider: Provider, input_path: Path | None) -> str:
    """Resolve credentials: API key first, then ADC on providers that accept it."""
    key = find_api_key(provider, input_path)
    if key:
        return key
    if provider.supports_adc:
        session = load_adc()
        if session is not None:
            provider.bind_adc(session)
            return ""
        die(
            f"No API key or Application Default Credentials for {provider.name}.\n"
            f"Either set {provider.env_keys[0]} (get one at {provider.key_url}):\n"
            f"  {provider.env_keys[0]}=...\n"
            f"or authenticate with ADC and retry:\n"
            f"  gcloud auth application-default login\n"
            f"  export GOOGLE_CLOUD_PROJECT=<project>   # quota / billing project\n"
            f"  # or: export GOOGLE_APPLICATION_CREDENTIALS=/path/to/sa.json"
        )
    die(
        f"No API key for {provider.name}. Set {provider.env_keys[0]} in your "
        f"environment or in a .env next to the input / in $HOME:\n"
        f"  {provider.env_keys[0]}=...\n"
        f"  (get one at {provider.key_url})"
    )
    raise SystemExit(1)  # unreachable; die() raises


# ── application default credentials (Gemini) ─────────────────────────────────

CLOUD_PLATFORM_SCOPE = "https://www.googleapis.com/auth/cloud-platform"
GENERATIVE_LANGUAGE_SCOPE = "https://www.googleapis.com/auth/generative-language"
# Service-account JWTs request both: cloud-platform is what Vertex/ADC expect,
# generative-language is what the Gemini Developer API documents for OAuth.
ADC_JWT_SCOPE = f"{CLOUD_PLATFORM_SCOPE} {GENERATIVE_LANGUAGE_SCOPE}"
OAUTH_TOKEN_URI = "https://oauth2.googleapis.com/token"
METADATA_ROOT = "http://metadata.google.internal/computeMetadata/v1"
ADC_EXPIRY_SKEW = 60


class AdcSession:
    """A refreshable OAuth access token from Application Default Credentials."""

    def __init__(
        self,
        token: str,
        expiry: float,
        project: str,
        refresher: Callable[[], tuple[str, float, str]],
    ) -> None:
        self._lock = threading.Lock()
        self._token = token
        self._expiry = expiry
        self.project = project
        self._refresher = refresher

    def headers(self) -> dict[str, str]:
        with self._lock:
            if time.time() >= self._expiry - ADC_EXPIRY_SKEW:
                token, expiry, project = self._refresher()
                self._token, self._expiry = token, expiry
                if project:
                    self.project = project
            out = {"Authorization": f"Bearer {self._token}"}
            if self.project:
                out["x-goog-user-project"] = self.project
            return out


def adc_well_known_path() -> Path:
    """`gcloud auth application-default login` writes here."""
    override = os.environ.get("CLOUDSDK_CONFIG")
    if override:
        return Path(override).expanduser() / "application_default_credentials.json"
    if os.name == "nt":
        appdata = os.environ.get("APPDATA", "")
        return Path(appdata) / "gcloud" / "application_default_credentials.json"
    return Path.home() / ".config" / "gcloud" / "application_default_credentials.json"


def quota_project_from_env() -> str:
    for name in ("GOOGLE_CLOUD_QUOTA_PROJECT", "GOOGLE_CLOUD_PROJECT", "GCLOUD_PROJECT", "CLOUDSDK_CORE_PROJECT"):
        value = os.environ.get(name, "").strip()
        if value:
            return value
    return ""


def _b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _rsa_sign(data: bytes, pem: str) -> bytes:
    """RS256 signature. cryptography if installed, else openssl (no pip dep)."""
    try:
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import padding

        key = serialization.load_pem_private_key(pem.encode(), password=None)
        return key.sign(data, padding.PKCS1v15(), hashes.SHA256())
    except ImportError:
        pass
    openssl = shutil.which("openssl")
    if not openssl:
        die(
            "Gemini ADC service-account keys need RS256 signing. Install openssl "
            "or the cryptography package, or use `gcloud auth application-default login`."
        )
    fd, path = tempfile.mkstemp(prefix="tts-adc-", suffix=".pem")
    try:
        with os.fdopen(fd, "w") as handle:
            handle.write(pem)
            handle.flush()
        os.chmod(path, 0o600)
        proc = subprocess.run([openssl, "dgst", "-sha256", "-sign", path], input=data, capture_output=True, check=False)
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass
    if proc.returncode != 0:
        err = (proc.stderr or b"").decode("utf-8", "replace").strip()
        die(f"openssl failed to sign the ADC service-account JWT: {err or proc.returncode}")
    return proc.stdout


def service_account_jwt(info: dict) -> str:
    """Signed JWT assertion for a service-account key file."""
    now = int(time.time())
    token_uri = str(info.get("token_uri") or OAUTH_TOKEN_URI)
    email = info.get("client_email")
    pem = info.get("private_key")
    if not isinstance(email, str) or not email or not isinstance(pem, str) or not pem:
        die("ADC service-account JSON is missing client_email or private_key.")
    header = _b64url(json.dumps({"alg": "RS256", "typ": "JWT"}, separators=(",", ":")).encode())
    claims = _b64url(
        json.dumps(
            {"iss": email, "scope": ADC_JWT_SCOPE, "aud": token_uri, "iat": now, "exp": now + 3600},
            separators=(",", ":"),
        ).encode()
    )
    signing_input = f"{header}.{claims}".encode()
    return f"{header}.{claims}.{_b64url(_rsa_sign(signing_input, pem))}"


def _form_post(url: str, fields: dict[str, str]) -> dict:
    raw = request_bytes(
        url,
        headers={"Content-Type": "application/x-www-form-urlencoded"},
        data=urllib.parse.urlencode(fields).encode(),
        timeout=30,
    )
    try:
        body = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        die(f"Expected JSON from {url}, got {len(raw)} bytes of something else.")
        raise SystemExit(1)
    if not isinstance(body, dict):
        die(f"Expected a JSON object from {url}, got {type(body).__name__}.")
    return body


def _token_from_oauth_response(body: dict) -> tuple[str, float]:
    token = body.get("access_token")
    if not isinstance(token, str) or not token:
        die(f"OAuth token response had no access_token: {json.dumps(body)[:400]}")
    expires = body.get("expires_in", 3600)
    try:
        lifetime = float(expires)
    except (TypeError, ValueError):
        lifetime = 3600.0
    return token, time.time() + max(lifetime, 60.0)


def refresh_authorized_user(info: dict) -> tuple[str, float, str]:
    client_id, client_secret, refresh = info.get("client_id"), info.get("client_secret"), info.get("refresh_token")
    if not all(isinstance(v, str) and v for v in (client_id, client_secret, refresh)):
        die("ADC authorized-user JSON is missing client_id, client_secret, or refresh_token.")
    token_uri = str(info.get("token_uri") or OAUTH_TOKEN_URI)
    body = _form_post(
        token_uri,
        {
            "grant_type": "refresh_token",
            "client_id": client_id,
            "client_secret": client_secret,
            "refresh_token": refresh,
        },
    )
    token, expiry = _token_from_oauth_response(body)
    project = str(info.get("quota_project_id") or "") or quota_project_from_env()
    return token, expiry, project


def refresh_service_account(info: dict) -> tuple[str, float, str]:
    token_uri = str(info.get("token_uri") or OAUTH_TOKEN_URI)
    body = _form_post(
        token_uri,
        {
            "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
            "assertion": service_account_jwt(info),
        },
    )
    token, expiry = _token_from_oauth_response(body)
    project = str(info.get("project_id") or "") or quota_project_from_env()
    return token, expiry, project


def _adc_session(refresher: Callable[[], tuple[str, float, str]], project_hint: str = "") -> AdcSession:
    token, expiry, project = refresher()
    return AdcSession(token, expiry, project or project_hint, refresher)


def adc_from_file(path: Path) -> AdcSession:
    try:
        info = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        die(f"Cannot read ADC file {path}: {exc}")
        raise SystemExit(1)
    if not isinstance(info, dict):
        die(f"ADC file {path} is not a JSON object.")
    kind = info.get("type")
    if kind == "authorized_user":
        return _adc_session(lambda: refresh_authorized_user(info), str(info.get("quota_project_id") or ""))
    if kind == "service_account":
        return _adc_session(lambda: refresh_service_account(info), str(info.get("project_id") or ""))
    session = adc_from_google_auth() or adc_from_gcloud()
    if session:
        return session
    die(
        f"ADC file {path} has type {kind!r}. This script handles authorized_user and "
        f"service_account natively; for other types install google-auth or use gcloud."
    )
    raise SystemExit(1)


def _on_gcp() -> bool:
    """Skip the metadata probe on a laptop — DNS for metadata.google.internal can hang."""
    if os.environ.get("GCE_METADATA_HOST") or os.environ.get("GCE_METADATA_IP") or os.environ.get("GCE_METADATA_ROOT"):
        return True
    if os.environ.get("K_SERVICE") or os.environ.get("FUNCTION_TARGET") or os.environ.get("CLOUD_RUN_JOB"):
        return True
    product = Path("/sys/class/dmi/id/product_name")
    try:
        return "Google" in product.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return False


def _metadata_get(path: str, timeout: float = 0.4) -> str | None:
    host = os.environ.get("GCE_METADATA_HOST") or os.environ.get("GCE_METADATA_IP")
    if host:
        root = host if "://" in host else f"http://{host}/computeMetadata/v1"
    else:
        root = os.environ.get("GCE_METADATA_ROOT") or METADATA_ROOT
    url = f"{root.rstrip('/')}/{path.lstrip('/')}"
    req = urllib.request.Request(url, headers={"Metadata-Flavor": "Google"}, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.read().decode("utf-8", "replace")
    except (urllib.error.URLError, TimeoutError, OSError, ValueError):
        return None


def refresh_metadata() -> tuple[str, float, str]:
    raw = _metadata_get("instance/service-accounts/default/token", timeout=2.0)
    if not raw:
        die("GCP metadata server returned no service-account token.")
    try:
        body = json.loads(raw)
    except json.JSONDecodeError:
        die(f"GCP metadata token was not JSON: {raw[:200]}")
        raise SystemExit(1)
    if not isinstance(body, dict):
        die("GCP metadata token was not a JSON object.")
    token, expiry = _token_from_oauth_response(body)
    project = quota_project_from_env() or (_metadata_get("project/project-id", timeout=2.0) or "").strip()
    return token, expiry, project


def adc_from_metadata() -> AdcSession | None:
    if not _on_gcp():
        return None
    probe = _metadata_get("instance/service-accounts/default/token")
    if not probe:
        return None
    return _adc_session(refresh_metadata)


def adc_from_google_auth() -> AdcSession | None:
    """Optional: the google-auth library covers WIF / impersonation if installed."""
    try:
        import google.auth
        import google.auth.transport.requests
    except ImportError:
        return None
    try:
        creds, project = google.auth.default(scopes=[CLOUD_PLATFORM_SCOPE, GENERATIVE_LANGUAGE_SCOPE])
        request = google.auth.transport.requests.Request()
        creds.refresh(request)
    except Exception:
        return None
    if not getattr(creds, "token", None):
        return None

    def refresh() -> tuple[str, float, str]:
        creds.refresh(request)
        expiry = creds.expiry.timestamp() if getattr(creds, "expiry", None) else time.time() + 3000
        quota = getattr(creds, "quota_project_id", None) or project or quota_project_from_env()
        return creds.token, expiry, quota or ""

    try:
        token, expiry, quota = refresh()
    except Exception:
        return None
    return AdcSession(token, expiry, quota, refresh)


def _gcloud_cmd(*args: str) -> str | None:
    gcloud = shutil.which("gcloud")
    if not gcloud:
        return None
    proc = subprocess.run([gcloud, *args], capture_output=True, text=True, check=False)
    if proc.returncode != 0:
        return None
    value = proc.stdout.strip()
    if not value or value == "(unset)":
        return None
    return value


def adc_from_gcloud() -> AdcSession | None:
    """Last resort: `gcloud auth application-default print-access-token`."""
    token = _gcloud_cmd("auth", "application-default", "print-access-token")
    if not token:
        return None
    project = quota_project_from_env() or _gcloud_cmd("config", "get-value", "project") or ""

    def refresh() -> tuple[str, float, str]:
        new_token = _gcloud_cmd("auth", "application-default", "print-access-token")
        if not new_token:
            die("gcloud auth application-default print-access-token failed.")
        new_project = quota_project_from_env() or _gcloud_cmd("config", "get-value", "project") or ""
        return new_token, time.time() + 3000, new_project

    return AdcSession(token, time.time() + 3000, project, refresh)


def load_adc() -> AdcSession | None:
    """Google ADC lookup: env file, well-known gcloud file, metadata, libraries, gcloud CLI."""
    explicit = os.environ.get("GOOGLE_APPLICATION_CREDENTIALS", "").strip()
    if explicit:
        path = Path(explicit).expanduser()
        if not path.is_file():
            die(f"GOOGLE_APPLICATION_CREDENTIALS is set but not a file: {path}")
        return adc_from_file(path)
    well_known = adc_well_known_path()
    if well_known.is_file():
        return adc_from_file(well_known)
    return adc_from_metadata() or adc_from_google_auth() or adc_from_gcloud()


# ── http ─────────────────────────────────────────────────────────────────────


def request_bytes(
    url: str,
    *,
    headers: dict[str, str] | None = None,
    data: bytes | None = None,
    method: str = "POST",
    timeout: int = 180,
    attempts: int = 3,
) -> bytes:
    """POST/GET with a short backoff on rate limits and transient server errors."""
    problem = "unknown error"
    for attempt in range(1, attempts + 1):
        req = urllib.request.Request(url, data=data, headers=headers or {}, method=method)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except urllib.error.HTTPError as exc:
            # Keep the body generous: several providers answer an unknown
            # voice by enumerating the ones they do have.
            detail = exc.read().decode("utf-8", "replace").strip()
            problem = f"HTTP {exc.code}: {detail[:1200]}"
            if exc.code not in RETRY_STATUS or attempt == attempts:
                break
        except urllib.error.URLError as exc:
            problem = f"network error: {exc.reason}"
            if attempt == attempts:
                break
        say(faint(f"  retrying after {problem.splitlines()[0][:80]}"))
        time.sleep(2 * attempt)
    die(problem)
    raise SystemExit(1)  # unreachable; die() raises


def request_json(url: str, **kwargs) -> dict:
    raw = request_bytes(url, **kwargs)
    try:
        body = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        die(f"Expected JSON from {url}, got {len(raw)} bytes of something else.")
        raise SystemExit(1)
    if not isinstance(body, dict):
        die(f"Expected a JSON object from {url}, got {type(body).__name__}.")
    return body


def json_body(payload: dict) -> bytes:
    return json.dumps(payload).encode("utf-8")


# ── providers ────────────────────────────────────────────────────────────────


class Provider:
    """A TTS backend. Subclasses implement `synthesize`; the rest is metadata."""

    name = ""
    env_keys: tuple[str, ...] = ()
    # Names this provider's key may be filed under in the `llm` CLI keystore.
    keystore_names: tuple[str, ...] = ()
    key_url = ""
    # When True, a missing API key is not fatal: Application Default
    # Credentials (gcloud ADC, a service-account JSON, or the GCP metadata
    # server) are used instead.
    supports_adc = False
    default_model = ""
    default_voice = ""
    # Voices we can name without asking the service. Empty means "ask the API"
    # (see `auto_voices`) rather than guess.
    voice_pool: tuple[str, ...] = ()
    max_chars = 2000
    default_format = "mp3"
    formats: dict[str, str] = {}
    default_sample_rate = 48000
    supports_rate = True
    # Native multi-speaker: how many voices in one request, 0 = none.
    max_dialogue_voices = 0
    dialogue_max_chars = 0
    # Whether the native multi-speaker call reliably keeps each speaker on the
    # voice it was given. When it doesn't, an explicit --speaker mapping is
    # honoured by falling back to one request per turn instead.
    native_keeps_voices = True

    def synthesize(self, turns: list[Turn], job: Job) -> bytes:
        raise NotImplementedError

    def voices(self, api_key: str) -> list[tuple[str, str]]:
        """(voice id, human label) pairs, for --list-voices."""
        return [(v, "") for v in self.voice_pool]

    def auto_voices(self, count: int, api_key: str) -> list[str]:
        """Voices to hand out to unmapped speakers, in order."""
        pool = list(self.voice_pool)
        if not pool:
            try:
                pool = [v for v, _ in self.voices(api_key)]
            except SystemExit:
                pool = []  # the catalog call failed; fall through to the hint
        if not pool:
            die(f"Cannot auto-assign voices for {self.name}. Map each speaker " f"explicitly: --speaker NAME=VOICE (see --list-voices).")
        if len(pool) < count:
            warn(f"{self.name}: only {len(pool)} voice(s) available for {count} speakers; reusing voices.")
        return [pool[i % len(pool)] for i in range(count)]

    def resolve_voice(self, voice: str, api_key: str) -> str:
        """Map a human-typed voice onto whatever the API wants."""
        return voice

    def notes(self) -> list[str]:
        """Extra lines printed under --list-voices."""
        return []

    def effective_model(self, model: str, dialogue: bool) -> str:
        """Some providers need a different model to voice a multi-speaker turn."""
        return model

    def bind_adc(self, session: AdcSession) -> None:
        """Keep an ADC token on this provider for subsequent requests."""
        self._adc = session


class Inworld(Provider):
    """Inworld Realtime TTS. HTTP Basic with a pre-base64'd key."""

    name = "inworld"
    env_keys = ("INWORLD_API_KEY",)
    keystore_names = ("inworld",)
    key_url = "https://platform.inworld.ai/api-keys"
    api_url = "https://api.inworld.ai/tts/v1/voice"
    voices_url = "https://api.inworld.ai/tts/v1/voices"
    default_model = "inworld-tts-2"
    default_voice = "Simon"
    max_chars = 2000
    default_format = "mp3"
    formats = {"mp3": "MP3", "wav": "LINEAR16", "opus": "OGG_OPUS", "flac": "FLAC"}
    default_sample_rate = 48000

    def _headers(self, api_key: str) -> dict[str, str]:
        return {"Authorization": f"Basic {api_key}", "Content-Type": "application/json"}

    def synthesize(self, turns: list[Turn], job: Job) -> bytes:
        turn = turns[0]  # no native dialogue: the planner sends one turn at a time
        audio_config: dict = {"audioEncoding": job.fmt_token, "sampleRateHertz": job.sample_rate}
        if abs(job.speaking_rate - 1.0) > 1e-9:
            audio_config["speakingRate"] = job.speaking_rate
        payload = {
            "text": turn.text,
            "voiceId": job.voice_for(turn.speaker),
            "modelId": job.model,
            "audioConfig": audio_config,
            "applyTextNormalization": "ON",
        }
        body = request_json(self.api_url, headers=self._headers(job.api_key), data=json_body(payload))
        audio_b64 = body.get("audioContent")
        if not audio_b64:
            die(f"No audioContent in Inworld response: {json.dumps(body)[:400]}")
        return base64.b64decode(audio_b64)

    def voices(self, api_key: str) -> list[tuple[str, str]]:
        body = request_json(self.voices_url, headers=self._headers(api_key), method="GET")
        out: list[tuple[str, str]] = []
        for entry in body.get("voices", []):
            if not isinstance(entry, dict):
                continue
            vid = entry.get("voiceId") or entry.get("name")
            if not vid:
                continue
            langs = ", ".join(entry.get("languages", [])) if isinstance(entry.get("languages"), list) else ""
            label = entry.get("displayName") or entry.get("description") or ""
            out.append((vid, " ".join(p for p in (label, f"({langs})" if langs else "") if p)))
        return out


class Gemini(Provider):
    """Gemini TTS. Returns raw 24 kHz mono 16-bit PCM, so we deliver WAV or PCM."""

    name = "gemini"
    # The first name is the TTS-scoped key in ~/.config/shell/secrets.zsh; the
    # generic ones are the fallback on a machine that doesn't have it.
    env_keys = ("GCP_SA_tts_GEMINI_API_API_KEY", "GEMINI_API_KEY", "GOOGLE_API_KEY")
    keystore_names = ("gemini", "google")
    key_url = "https://aistudio.google.com/apikey"
    supports_adc = True
    api_url = "https://generativelanguage.googleapis.com/v1beta/interactions"
    default_model = "gemini-3.1-flash-tts-preview"
    default_voice = "Kore"
    voice_pool = (
        "Zephyr", "Puck", "Charon", "Kore", "Fenrir", "Leda", "Orus", "Aoede",
        "Callirrhoe", "Autonoe", "Enceladus", "Iapetus", "Umbriel", "Algieba",
        "Despina", "Erinome", "Algenib", "Rasalgethi", "Laomedeia", "Achernar",
        "Alnilam", "Schedar", "Gacrux", "Pulcherrima", "Achird", "Zubenelgenubi",
        "Vindemiatrix", "Sadachbia", "Sadaltager", "Sulafat",
    )  # fmt: skip
    max_chars = 3000
    default_format = "wav"
    formats = {"wav": "pcm", "pcm": "pcm"}
    default_sample_rate = 24000
    supports_rate = False
    max_dialogue_voices = 2
    dialogue_max_chars = 3000

    def _headers(self, job: Job) -> dict[str, str]:
        headers = {"Content-Type": "application/json"}
        if job.api_key:
            headers["x-goog-api-key"] = job.api_key
            return headers
        adc = getattr(self, "_adc", None)
        if adc is None:
            die("No credentials for gemini. Set GEMINI_API_KEY or configure Application Default Credentials.")
        headers.update(adc.headers())
        return headers

    def synthesize(self, turns: list[Turn], job: Job) -> bytes:
        speakers = list(dict.fromkeys(t.speaker for t in turns if t.speaker))
        if len(speakers) > 1:
            names = " and ".join(speakers)
            text = f"TTS the following conversation between {names}:\n" + "\n".join(f"{t.speaker}: {t.text}" for t in turns)
            speech_config = [{"speaker": s, "voice": job.voice_for(s)} for s in speakers]
        else:
            text = "\n\n".join(t.text for t in turns)
            speech_config = [{"voice": job.voice_for(speakers[0] if speakers else None)}]
        payload = {
            "model": job.model,
            "input": text,
            "response_format": {"type": "audio"},
            "generation_config": {"speech_config": speech_config},
        }
        body = request_json(self.api_url, headers=self._headers(job), data=json_body(payload))
        return base64.b64decode(_extract_gemini_audio(body))


def _extract_gemini_audio(body: dict) -> str:
    """Pull the base64 audio out of a Gemini response.

    The TTS endpoint is a preview surface and has already moved once
    (`generateContent` -> `interactions`), so try the documented paths, then
    the legacy one, then fall back to the largest base64-looking blob.
    """
    for path in (("interaction", "output_audio", "data"), ("output_audio", "data")):
        cursor: object = body
        for key in path:
            if isinstance(cursor, dict) and key in cursor:
                cursor = cursor[key]
            else:
                cursor = None
                break
        if isinstance(cursor, str) and cursor:
            return cursor
    try:
        legacy = body["candidates"][0]["content"]["parts"][0]["inlineData"]["data"]
        if isinstance(legacy, str) and legacy:
            return legacy
    except (KeyError, IndexError, TypeError):
        pass
    blob = _largest_string(body)
    if blob and len(blob) > 512:
        return blob
    die(f"No audio in Gemini response: {json.dumps(body)[:400]}")
    raise SystemExit(1)  # unreachable; die() raises


def _largest_string(node: object) -> str | None:
    if isinstance(node, str):
        return node
    children = node.values() if isinstance(node, dict) else node if isinstance(node, list) else []
    best: str | None = None
    for child in children:
        found = _largest_string(child)
        if found is not None and (best is None or len(found) > len(best)):
            best = found
    return best


def _short_voice(name: str) -> str:
    """ "Sarah - Mature, Reassuring, Confident" -> "Sarah"."""
    return name.split(" - ", 1)[0].strip()


class ElevenLabs(Provider):
    """ElevenLabs. Voice names are resolved to ids against the account."""

    name = "elevenlabs"
    env_keys = ("ELEVENLABS_API_KEY", "ELEVEN_API_KEY", "XI_API_KEY")
    keystore_names = ("elevenlabs", "eleven_labs")
    key_url = "https://elevenlabs.io/app/settings/api-keys"
    base_url = "https://api.elevenlabs.io/v1"
    default_model = "eleven_multilingual_v2"
    dialogue_model = "eleven_v3"
    # No default name: voice ids are account-specific and the stock library
    # differs per account, so an unset voice means "the first one you have".
    default_voice = ""
    max_chars = 2500
    default_format = "mp3"
    formats = {
        "mp3": "mp3_44100_128",
        "wav": "wav_44100",
        "opus": "opus_48000_128",
        "pcm": "pcm_24000",
    }
    max_dialogue_voices = 10
    dialogue_max_chars = 2000
    # text-to-dialogue takes a voice_id per input but is reported not to hold
    # the assigned voices across a long exchange. It still sounds better than
    # isolated turns, so it stays the default when voices are auto-assigned and
    # only the separation matters; an explicit --speaker mapping switches to
    # one request per turn, where a voice cannot drift. --dialogue-mode forces
    # either way.
    native_keeps_voices = False

    def __init__(self) -> None:
        self._catalog: list[tuple[str, str]] | None = None

    def _headers(self, api_key: str) -> dict[str, str]:
        return {"xi-api-key": api_key, "Content-Type": "application/json"}

    def _fetch_catalog(self, api_key: str) -> list[tuple[str, str]]:
        if self._catalog is None:
            body = request_json(f"{self.base_url}/voices", headers=self._headers(api_key), method="GET")
            self._catalog = [
                (v["voice_id"], v.get("name", "")) for v in body.get("voices", []) if isinstance(v, dict) and v.get("voice_id")
            ]
        return self._catalog

    def voices(self, api_key: str) -> list[tuple[str, str]]:
        return self._fetch_catalog(api_key)

    def auto_voices(self, count: int, api_key: str) -> list[str]:
        catalog = self._fetch_catalog(api_key)
        if not catalog:
            die("No voices on this ElevenLabs account; map speakers with --speaker NAME=VOICE.")
        if len(catalog) < count:
            warn(f"elevenlabs: only {len(catalog)} voice(s) for {count} speakers; reusing voices.")
        return [catalog[i % len(catalog)][0] for i in range(count)]

    def resolve_voice(self, voice: str, api_key: str) -> str:
        """Accept either a voice id or a voice name as shown in the app."""
        catalog = self._fetch_catalog(api_key)
        if not voice:
            if not catalog:
                die("No voices on this ElevenLabs account. Pass --voice with an id.")
            return catalog[0][0]
        if voice in {vid for vid, _ in catalog}:
            return voice
        if not catalog:
            return voice  # let the API decide; it may be a shared-library id
        # Stock voices are named "Sarah - Mature, Reassuring, Confident", so
        # match the leading segment as well as the whole string.
        wanted = voice.casefold()
        for vid, name in catalog:
            if wanted in (name.casefold(), _short_voice(name).casefold()):
                return vid
        prefixed = [(vid, name) for vid, name in catalog if _short_voice(name).casefold().startswith(wanted)]
        if len(prefixed) == 1:
            return prefixed[0][0]
        known = ", ".join(sorted(_short_voice(name) for _, name in catalog if name))
        if len(prefixed) > 1:
            die(f"Ambiguous ElevenLabs voice {voice!r}: {', '.join(_short_voice(n) for _, n in prefixed)}")
        die(f"Unknown ElevenLabs voice {voice!r}. Available: {known}")
        raise SystemExit(1)  # unreachable; die() raises

    def effective_model(self, model: str, dialogue: bool) -> str:
        """Only eleven_v3 voices a dialogue; keep an explicit --model as given."""
        return self.dialogue_model if dialogue and model == self.default_model else model

    def synthesize(self, turns: list[Turn], job: Job) -> bytes:
        query = urllib.parse.urlencode({"output_format": job.fmt_token})
        speakers = [t.speaker for t in turns if t.speaker]
        if len(set(speakers)) > 1:
            payload = {
                "inputs": [{"text": t.text, "voice_id": self.resolve_voice(job.voice_for(t.speaker), job.api_key)} for t in turns],
                "model_id": job.model,
                "apply_text_normalization": "auto",
            }
            url = f"{self.base_url}/text-to-dialogue?{query}"
        else:
            turn = turns[0]
            voice_id = self.resolve_voice(job.voice_for(turn.speaker), job.api_key)
            payload = {
                "text": "\n\n".join(t.text for t in turns),
                "model_id": job.model,
                "apply_text_normalization": "auto",
            }
            if abs(job.speaking_rate - 1.0) > 1e-9:
                payload["voice_settings"] = {"speed": job.speaking_rate}
            url = f"{self.base_url}/text-to-speech/{urllib.parse.quote(voice_id)}?{query}"
        return request_bytes(url, headers=self._headers(job.api_key), data=json_body(payload))


class OpenRouter(Provider):
    """OpenRouter's OpenAI-shaped /audio/speech endpoint. Returns raw audio."""

    name = "openrouter"
    env_keys = ("OPENROUTER_API_KEY",)
    keystore_names = ("openrouter",)
    key_url = "https://openrouter.ai/keys"
    api_url = "https://openrouter.ai/api/v1/audio/speech"
    models_url = "https://openrouter.ai/api/v1/models?output_modalities=speech"
    default_model = "hexgrad/kokoro-82m"
    default_voice = "af_heart"
    # Voice names belong to the model, not to OpenRouter, and there is no
    # voices API. These are the default model's; pass --model something-else
    # and you must pass its own --voice names too (an unknown voice comes back
    # as a 400 that usually lists the valid ones).
    voice_pool = (
        "af_heart", "af_bella", "af_nicole", "af_sarah",
        "am_adam", "am_michael", "bf_emma", "bm_george",
    )  # fmt: skip
    max_chars = 4000
    default_format = "mp3"
    # The endpoint itself only encodes mp3 and pcm; wav is pcm that we wrap.
    # PCM is 24 kHz mono for the models seen so far — override --sample-rate
    # if a model differs, or the WAV will play at the wrong speed.
    formats = {"mp3": "mp3", "pcm": "pcm", "wav": "pcm"}
    default_sample_rate = 24000

    def voices(self, api_key: str) -> list[tuple[str, str]]:
        return [(v, f"({self.default_model})") for v in self.voice_pool]

    def notes(self) -> list[str]:
        """Voices are per-model, so at least name the models that can speak."""
        try:
            body = request_json(self.models_url, method="GET", attempts=1)
        except SystemExit:
            return ["Voices are model-specific — see each model's page on openrouter.ai."]
        lines = ["", "Speech-capable models (voices are listed on each model's page):"]
        lines += [f"  {m['id']}" for m in body.get("data", []) if isinstance(m, dict) and m.get("id")]
        return lines

    def synthesize(self, turns: list[Turn], job: Job) -> bytes:
        turn = turns[0]  # no native dialogue: one turn per request
        payload = {
            "model": job.model,
            "input": turn.text,
            "voice": job.voice_for(turn.speaker),
            "response_format": job.fmt_token,
        }
        if abs(job.speaking_rate - 1.0) > 1e-9:
            payload["speed"] = job.speaking_rate
        headers = {
            "Authorization": f"Bearer {job.api_key}",
            "Content-Type": "application/json",
            "X-Title": "text-to-speech",
        }
        return request_bytes(self.api_url, headers=headers, data=json_body(payload))


PROVIDERS: dict[str, Provider] = {p.name: p for p in (Inworld(), Gemini(), ElevenLabs(), OpenRouter())}
DEFAULT_PROVIDER = os.environ.get("TTS_PROVIDER", "gemini")


# ── markdown / transcript preparation ────────────────────────────────────────

FRONTMATTER_RE = re.compile(r"\A---\r?\n.*?\r?\n---[ \t]*\r?\n", re.DOTALL)
HTML_COMMENT_RE = re.compile(r"<!--.*?-->", re.DOTALL)
CODE_FENCE_RE = re.compile(r"^\s*(?:```|~~~)")
HEADING_RE = re.compile(r"^\s*(#{1,6})\s+(.*)$")
TRANSCRIPT_HEADING_RE = re.compile(r"^\s*(#{1,6})\s+transcript\b", re.IGNORECASE)
RULE_RE = re.compile(r"^\s*(?:-{3,}|\*{3,}|_{3,})\s*$")
BLOCKQUOTE_RE = re.compile(r"^\s*>")
# "[00:00] ", "[1:02:33] ", "[00:31–01:05] ", "(00:14)" — only ever leading.
TIMESTAMP_RE = re.compile(r"^\s*[\[(]\s*\d{1,2}:\d{2}(?::\d{2})?" r"(?:\s*[–—-]\s*\d{1,2}:\d{2}(?::\d{2})?)?\s*[\])]\s*")
WIKILINK_RE = re.compile(r"\[\[([^\]|]+)(?:\|([^\]]+))?\]\]")
MD_LINK_RE = re.compile(r"!?\[([^\]]*)\]\([^)]*\)")
# Italic parentheticals are stage directions in a transcript: *(laughs)*.
STAGE_RE = re.compile(r"[*_]{1,2}\(\s*[^)]*\)[*_]{1,2}")
EMPHASIS_RES = (
    re.compile(r"\*\*([^*]+)\*\*"),
    re.compile(r"\*([^*\n]+)\*"),
    re.compile(r"__([^_]+)__"),
    re.compile(r"(?<![A-Za-z0-9_])_([^_\n]+)_(?![A-Za-z0-9_])"),
    re.compile(r"`([^`]+)`"),
)

# Speaker labels, tried in order. Bold forms are matched before the bare one so
# "**Level: report.** A constructed artifact" cannot be read as a turn: the
# bold segment has to close around the name, and `valid_speaker` then rejects
# anything with sentence punctuation in it.
SPEAKER_RES = (
    re.compile(r"^\s*\*\*(?P<name>[^*\n]+?):?\*\*\s*:?\s+(?P<text>\S.*)$"),  # **Name** / **Name:**
    re.compile(r"^\s*__(?P<name>[^_\n]+?):?__\s*:?\s+(?P<text>\S.*)$"),
    re.compile(r"^\s*\[(?P<name>[^\]\n]+?)\]\s*:\s+(?P<text>\S.*)$"),  # [Name]:
    re.compile(r"^\s*(?P<name>[^\s*_\[][^:\n]{0,39}?)\s*:\s+(?P<text>\S.*)$"),  # Name:
)


def valid_speaker(name: str) -> bool:
    """A speaker label is short, word-like, and carries no sentence punctuation."""
    name = name.strip()
    if not name or len(name) > 40 or len(name.split()) > 4:
        return False
    if name.endswith(".") or any(ch in name for ch in ":,;!?*_"):
        return False
    return name[0].isalpha() or name[0] == "["


def match_speaker(line: str) -> tuple[str, str] | None:
    for pattern in SPEAKER_RES:
        match = pattern.match(line)
        if match and valid_speaker(match.group("name")):
            return match.group("name").strip(), match.group("text").strip()
    return None


def strip_inline(text: str) -> str:
    """Remove markup a voice would otherwise have to pronounce."""
    text = STAGE_RE.sub("", text)
    text = WIKILINK_RE.sub(lambda m: m.group(2) or m.group(1), text)
    text = MD_LINK_RE.sub(r"\1", text)
    for pattern in EMPHASIS_RES:
        text = pattern.sub(r"\1", text)
    return re.sub(r"[ \t]{2,}", " ", text).strip()


def transcript_section(lines: list[str]) -> list[str]:
    """If the document has a `# Transcript` heading, keep only that section."""
    for index, line in enumerate(lines):
        match = TRANSCRIPT_HEADING_RE.match(line)
        if not match:
            continue
        level = len(match.group(1))
        section = lines[index + 1 :]
        for end, later in enumerate(section):
            heading = HEADING_RE.match(later)
            if heading and len(heading.group(1)) <= level:
                return section[:end]
        return section
    return lines


def prepare_text(raw: str) -> str:
    """Strip a note down to what should be spoken.

    Handles the vault's transcript template: YAML frontmatter, a `# Transcript`
    section, `> [!note]` callouts, `[00:00]` / `[00:31–01:05]` timings, wiki
    and markdown links, and stage directions. Speaker labels survive — they are
    parsed out afterwards by `parse_turns`.
    """
    text = FRONTMATTER_RE.sub("", raw)
    text = HTML_COMMENT_RE.sub("", text)

    kept: list[str] = []
    in_code = False
    for line in transcript_section(text.splitlines()):
        if CODE_FENCE_RE.match(line):
            in_code = not in_code
            continue
        if in_code or BLOCKQUOTE_RE.match(line) or RULE_RE.match(line) or HEADING_RE.match(line):
            continue
        kept.append(TIMESTAMP_RE.sub("", line))
    return "\n".join(kept).strip()


# ── transcript parsing ───────────────────────────────────────────────────────


def parse_turns(text: str) -> list[Turn]:
    """Split labelled speech into turns; unlabelled lines continue the previous turn."""
    turns: list[Turn] = []
    buffer: list[str] = []
    speaker: str | None = None

    def flush() -> None:
        nonlocal buffer
        body = strip_inline("\n".join(buffer))
        if body:
            turns.append(Turn(speaker, body))
        buffer = []

    for line in text.splitlines():
        label = match_speaker(line)
        if label:
            flush()
            speaker, first = label
            buffer = [first]
        else:
            buffer.append(line)
    flush()
    return turns


def drop_preamble(turns: list[Turn]) -> tuple[list[Turn], int]:
    """Unlabelled text ahead of the first speaker is a document header, not speech."""
    for index, turn in enumerate(turns):
        if turn.speaker:
            return turns[index:], sum(len(t.text) for t in turns[:index])
    return turns, 0


def looks_like_dialogue(turns: list[Turn]) -> bool:
    """Two or more speakers, at least one of them twice, carrying most of the text.

    The "at least one twice" rule is what keeps a sectioned brief
    ("Headlines: ... Risks: ...") from being mistaken for a conversation:
    section labels appear once each, speakers come back. A genuine two-line
    exchange is missed, and `--dialogue` forces it.
    """
    labelled = [t for t in turns if t.speaker]
    speakers = {t.speaker for t in labelled}
    if len(speakers) < 2 or len(labelled) <= len(speakers):
        return False
    spoken = sum(len(t.text) for t in labelled)
    total = sum(len(t.text) for t in turns) or 1
    return spoken / total >= 0.5


# ── chunking ─────────────────────────────────────────────────────────────────


def chunk_text(text: str, limit: int) -> list[str]:
    """Split into <=limit pieces, preferring paragraph, then sentence, then
    word boundaries. Never splits mid-word."""
    text = text.strip()
    if len(text) <= limit:
        return [text] if text else []

    # First split on blank lines (paragraph boundaries), keeping structure.
    paragraphs = re.split(r"\n\s*\n", text)
    chunks: list[str] = []
    buf = ""

    def flush():
        nonlocal buf
        if buf.strip():
            chunks.append(buf.strip())
        buf = ""

    for para in paragraphs:
        para = para.strip()
        if not para:
            continue
        # If the paragraph itself fits with the buffer, append it.
        candidate = (buf + "\n\n" + para).strip() if buf else para
        if len(candidate) <= limit:
            buf = candidate
            continue
        # Buffer + para too big: flush buffer, then handle para on its own.
        flush()
        if len(para) <= limit:
            buf = para
            continue
        # Paragraph alone exceeds limit: split into sentences.
        for sentence in _split_sentences(para):
            cand = (buf + " " + sentence).strip() if buf else sentence
            if len(cand) <= limit:
                buf = cand
            else:
                flush()
                if len(sentence) <= limit:
                    buf = sentence
                else:
                    # Pathological long sentence: split on words.
                    for piece in _split_words(sentence, limit):
                        if len(piece) <= limit:
                            if buf and len(buf) + 1 + len(piece) <= limit:
                                buf = (buf + " " + piece).strip()
                            else:
                                flush()
                                buf = piece
    flush()
    return chunks


def _split_sentences(text: str) -> list[str]:
    # Break after . ! ? followed by whitespace. Good enough for a TTS script,
    # which is already short, clean sentences.
    parts = re.split(r"(?<=[.!?])\s+", text.strip())
    return [p.strip() for p in parts if p.strip()]


def _split_words(text: str, limit: int) -> list[str]:
    words = text.split()
    out, buf = [], ""
    for w in words:
        cand = (buf + " " + w).strip() if buf else w
        if len(cand) <= limit:
            buf = cand
        else:
            if buf:
                out.append(buf)
            buf = w
    if buf:
        out.append(buf)
    return out


def plan_requests(turns: list[Turn], provider: Provider, native_dialogue: bool) -> list[Request]:
    """Turn the parsed script into provider-sized requests."""
    if native_dialogue:
        limit = provider.dialogue_max_chars or provider.max_chars
        batches: list[Request] = []
        current: list[Turn] = []
        size = 0
        for turn in turns:
            for piece in chunk_text(turn.text, limit - (len(turn.speaker or "") + 2)):
                part = Turn(turn.speaker, piece)
                if current and size + part.cost() > limit:
                    batches.append(Request(current, native=True))
                    current, size = [], 0
                current.append(part)
                size += part.cost()
        if current:
            batches.append(Request(current, native=True))
        return batches

    # One request per turn, except that consecutive turns by the same speaker
    # are read as one stretch — fewer calls, and the prosody carries across.
    requests: list[Request] = []
    for speaker, group in groupby(turns, key=lambda t: t.speaker):
        body = "\n\n".join(t.text for t in group)
        for piece in chunk_text(body, provider.max_chars):
            requests.append(Request([Turn(speaker, piece)]))
    return requests


# ── audio joining ────────────────────────────────────────────────────────────


def join_audio(parts: list[bytes], fmt: str, sample_rate: int) -> bytes:
    """Concatenate the parts into one playable file."""
    if fmt == "wav":
        return _join_wav(parts, sample_rate)
    if len(parts) > 1 and fmt not in CONCAT_SAFE:
        die(f"{fmt} parts cannot be joined; use --format mp3 or shorten the input.")
    if fmt == "mp3":
        return _join_mp3(parts)
    return b"".join(parts)


def _join_mp3(parts: list[bytes]) -> bytes:
    """Drop each part's ID3 tags before concatenating.

    Providers that tag their output (ElevenLabs ships an ID3v2.4 header on
    every response) would otherwise leave a tag sitting mid-stream at every
    join, which decoders report as a missing header and resync past. The first
    part keeps its leading tag — that one is where a tag belongs.
    """
    if len(parts) == 1:
        return parts[0]
    joined = [_strip_id3(parts[0], leading=False)]
    joined += [_strip_id3(p) for p in parts[1:]]
    return b"".join(joined)


def _strip_id3(data: bytes, leading: bool = True) -> bytes:
    """Remove ID3v2 tags from the front and an ID3v1 tag from the end."""
    while leading and data[:3] == b"ID3" and len(data) >= 10:
        size = 0
        for byte in data[6:10]:
            if byte & 0x80:  # not a syncsafe integer: not a tag we understand
                return data
            size = (size << 7) | byte
        end = 10 + size + (10 if data[5] & 0x10 else 0)  # bit 4 = footer present
        if end >= len(data):
            return data
        data = data[end:]
    if len(data) >= 128 and data[-128:-125] == b"TAG":
        data = data[:-128]
    return data


def _join_wav(parts: list[bytes], sample_rate: int) -> bytes:
    """Demux RIFF parts (or take raw PCM) and write one valid WAV file."""
    frames: list[bytes] = []
    channels, width, rate = 1, 2, sample_rate
    for part in parts:
        if part[:4] == b"RIFF":
            with wave.open(io.BytesIO(part), "rb") as src:
                channels, width, rate = src.getnchannels(), src.getsampwidth(), src.getframerate()
                frames.append(src.readframes(src.getnframes()))
        else:
            frames.append(part)  # raw PCM (Gemini, Inworld LINEAR16 without header)
    buf = io.BytesIO()
    with wave.open(buf, "wb") as out:
        out.setnchannels(channels)
        out.setsampwidth(width)
        out.setframerate(rate)
        out.writeframes(b"".join(frames))
    return buf.getvalue()


# ── cli ──────────────────────────────────────────────────────────────────────


def synthesize_all(requests: list[Request], provider: Provider, job: Job, jobs: int) -> list[bytes]:
    """Run the plan, in order. A long transcript is hundreds of small calls, so
    they can overlap — results are still assembled in request order."""
    total = len(requests)
    if jobs == 1 or total == 1:
        parts = []
        for i, req in enumerate(requests, 1):
            with ui.spin(f"synthesizing {i}/{total} ({req.chars} chars)"):
                parts.append(provider.synthesize(req.turns, job))
            say(faint(f"  [{i}/{total}] {len(parts[-1]) / 1024:.0f} KB"))
        return parts

    parts_by_index: dict[int, bytes] = {}
    say(faint(f"  {total} requests, {jobs} at a time"))
    with ThreadPoolExecutor(max_workers=jobs) as pool:
        futures = {pool.submit(provider.synthesize, req.turns, job): i for i, req in enumerate(requests)}
        try:
            for done, future in enumerate(as_completed(futures), 1):
                parts_by_index[futures[future]] = future.result()
                if done % 10 == 0 or done == total:
                    say(faint(f"  [{done}/{total}] done"))
        except BaseException:
            pool.shutdown(wait=False, cancel_futures=True)
            raise
    return [parts_by_index[i] for i in range(total)]


def parse_speaker_flags(values: list[str]) -> dict[str, str]:
    mapping: dict[str, str] = {}
    for raw in values:
        name, sep, voice = raw.partition("=")
        if not sep or not name.strip() or not voice.strip():
            die(f"--speaker expects NAME=VOICE, got {raw!r}")
        mapping[name.strip()] = voice.strip()
    return mapping


def read_input(spec: str) -> tuple[str, Path | None]:
    if spec == "-":
        return sys.stdin.read().strip(), None
    path = Path(spec).expanduser()
    if not path.is_file():
        die(f"Input not found: {path}")
    text = path.read_text(encoding="utf-8").strip()
    if not text:
        die(f"Input is empty: {path}")
    return text, path


def build_parser() -> argparse.ArgumentParser:
    ap = ui.parser(
        description="Text (or a multi-voice transcript) -> spoken audio.",
        banner_command="text-to-speech",
        banner_subtitle="inworld · gemini · elevenlabs · openrouter",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "Speakers: a line like 'Alice: ...' starts a turn. With two or more\n"
            "speakers each gets its own voice (--speaker NAME=VOICE, else auto).\n"
            "Keys: INWORLD_API_KEY / GEMINI_API_KEY / ELEVENLABS_API_KEY /\n"
            "OPENROUTER_API_KEY, from the environment or a .env.\n"
            "Gemini also accepts Application Default Credentials when no key\n"
            "is set: gcloud auth application-default login,\n"
            "GOOGLE_APPLICATION_CREDENTIALS, or the GCE/Cloud Run metadata server."
        ),
    )
    ap.add_argument("input", nargs="?", help="Path to the text script, or - for stdin.")
    ap.add_argument(
        "-p",
        "--provider",
        default=DEFAULT_PROVIDER,
        choices=sorted(PROVIDERS),
        help=f"TTS backend (default: {DEFAULT_PROVIDER}; $TTS_PROVIDER).",
    )
    ap.add_argument("--voice", help="Voice for unlabelled text (default: the provider's).")
    ap.add_argument(
        "--speaker",
        action="append",
        default=[],
        metavar="NAME=VOICE",
        help="Voice for one transcript speaker. Repeatable.",
    )
    ap.add_argument("--model", help="Model id (default: the provider's).")
    ap.add_argument(
        "--format",
        choices=sorted(EXT_BY_FORMAT),
        help="Audio container (default: the provider's).",
    )
    ap.add_argument(
        "--provider-format",
        metavar="TOKEN",
        help="Send this raw format token instead of the mapped one (e.g. mp3_22050_32).",
    )
    ap.add_argument("--rate", type=float, default=1.0, help="Speaking rate 0.5-1.5 (default: 1.0).")
    ap.add_argument("--sample-rate", type=int, help="Sample rate Hz (default: the provider's).")
    ap.add_argument("--out", help="Output audio path (default: input with the audio extension).")
    ap.add_argument("--print-output", action="store_true", help="Print the generated audio path to stdout.")
    ap.add_argument(
        "-j",
        "--jobs",
        type=int,
        default=4,
        help="Requests in flight at once (default: 4). 1 = strictly sequential.",
    )
    dialogue = ap.add_mutually_exclusive_group()
    dialogue.add_argument("--dialogue", action="store_true", help="Force multi-voice transcript mode.")
    dialogue.add_argument("--no-dialogue", action="store_true", help="Read the file as one voice.")
    ap.add_argument(
        "--raw",
        action="store_true",
        help="Speak the file verbatim: no frontmatter, markdown or timestamp stripping.",
    )
    ap.add_argument(
        "--dialogue-mode",
        choices=("auto", "native", "per-turn"),
        default="auto",
        help=(
            "How to voice a transcript: 'per-turn' sends one request per speaker "
            "stretch, 'native' uses the provider's multi-speaker call. Default auto "
            "= per-turn on elevenlabs (its dialogue endpoint loses the voices), "
            "native elsewhere."
        ),
    )
    ap.add_argument("--list-voices", action="store_true", help="List the provider's voices and exit.")
    ap.add_argument("--dry-run", action="store_true", help="Report the plan; no API call, no cost.")
    return ap


def main() -> int:
    args = build_parser().parse_args()
    provider = PROVIDERS[args.provider]

    if args.list_voices:
        # A provider with a static pool can answer without spending a key.
        api_key = "" if provider.voice_pool else load_api_key(provider, None)
        entries = provider.voices(api_key)
        if not entries:
            warn(f"{provider.name} exposes no voice list; pass --voice with a name from its docs.")
            return 1
        say(strong(f"{provider.name} voices ({len(entries)})"))
        for vid, label in entries:
            say(f"  {vid}{faint('  ' + label) if label else ''}")
        for line in provider.notes():
            say(faint(line))
        return 0

    if not args.input:
        die("Nothing to speak. Pass a text file (or - for stdin), or use --list-voices.")

    fmt = args.format or provider.default_format
    if fmt not in provider.formats:
        die(f"{provider.name} cannot produce {fmt}; it supports " f"{', '.join(sorted(provider.formats))}.")
    fmt_token = args.provider_format or provider.formats[fmt]
    sample_rate = args.sample_rate or provider.default_sample_rate
    if abs(args.rate - 1.0) > 1e-9 and not provider.supports_rate:
        warn(f"{provider.name} has no speaking-rate control; --rate is ignored.")

    raw, in_path = read_input(args.input)
    text = raw if args.raw else prepare_text(raw)
    if not text:
        die("Nothing left to speak after stripping markup. Use --raw to read the file verbatim.")
    turns = parse_turns(text)
    is_dialogue = args.dialogue or (not args.no_dialogue and (bool(args.speaker) or looks_like_dialogue(turns)))
    if is_dialogue:
        turns, skipped = drop_preamble(turns)
        if skipped:
            warn(f"Skipped {skipped} chars of preamble before the first speaker.")
    else:
        turns = [Turn(None, strip_inline(text) if not args.raw else text)]

    speakers = list(dict.fromkeys(t.speaker for t in turns if t.speaker))
    explicit = parse_speaker_flags(args.speaker)
    can_native = is_dialogue and 1 < len(speakers) <= provider.max_dialogue_voices
    if args.dialogue_mode == "native" and is_dialogue and not can_native:
        die(
            f"{provider.name} cannot voice {len(speakers)} speakers in one request "
            f"(limit {provider.max_dialogue_voices or 'none'}). Use --dialogue-mode per-turn."
        )
    if args.dialogue_mode == "auto":
        # Naming the voices means the caller cares which is which, so prefer the
        # path where a voice cannot drift. Auto-assigned voices only have to be
        # distinct, so take the better-sounding native call.
        native = can_native and (provider.native_keeps_voices or not explicit)
    else:
        native = can_native and args.dialogue_mode == "native"
    if can_native and not native and args.dialogue_mode == "auto" and explicit:
        warn(
            f"{provider.name}: using one request per turn so the --speaker voices hold. "
            "--dialogue-mode native sounds better but may not keep them."
        )
    requests = plan_requests(turns, provider, native)
    if not requests:
        die("Nothing to speak: the input has no readable text.")

    if in_path is None and not args.out and not args.dry_run:
        die("Reading from stdin needs an explicit --out path.")
    out_path = (
        Path(args.out).expanduser()
        if args.out
        else (in_path.with_suffix(EXT_BY_FORMAT[fmt]) if in_path else Path("speech" + EXT_BY_FORMAT[fmt]))
    )

    model = provider.effective_model(args.model or provider.default_model, native)
    ui.print_banner("text-to-speech", f"{provider.name} · {model}")
    say(f"{strong('Input')}   {in_path.name if in_path else '<stdin>'}")
    mode = "dialogue" if is_dialogue else "single voice"
    say(f"{strong('Mode')}    {mode}" + (f" · {len(speakers)} speakers" if speakers else ""))
    total = sum(r.chars for r in requests)
    say(f"{strong('Plan')}    {total} chars -> {len(requests)} request(s)" + (" (native multi-speaker)" if native else ""))
    for i, req in enumerate(requests, 1):
        say(faint(f"  [{i}] {req.chars:>5} chars  {req.label()}"))

    unknown = [name for name in explicit if name not in speakers]
    if unknown:
        warn(f"--speaker names not found in the transcript: {', '.join(unknown)}")

    if args.dry_run:
        if speakers:
            say(strong("Voices"))
            for name in speakers:
                say(f"  {name} -> {explicit.get(name, faint('auto'))}")
        say(faint("\nDry run: no audio generated."))
        return 0

    api_key = load_api_key(provider, in_path)
    adc = getattr(provider, "_adc", None)
    if not api_key and adc is not None:
        if adc.project:
            say(f"{strong('Auth')}    ADC · {adc.project}")
        else:
            warn("ADC has no quota project; set GOOGLE_CLOUD_PROJECT if Google bills this request to a project.")
            say(f"{strong('Auth')}    ADC")
    voice = args.voice or provider.default_voice
    speaker_voices = dict(explicit)
    unmapped = [s for s in speakers if s not in speaker_voices]
    if unmapped:
        if len(speakers) == 1:
            speaker_voices[unmapped[0]] = voice
        else:
            for name, auto in zip(unmapped, provider.auto_voices(len(unmapped), api_key)):
                speaker_voices[name] = auto

    # Resolve up front (and single-threaded): a bad voice name should cost
    # nothing, and it warms the catalog before any worker needs it.
    speaker_voices = {name: provider.resolve_voice(v, api_key) for name, v in speaker_voices.items()}
    if not speakers:
        resolved = provider.resolve_voice(voice, api_key)
        shown = resolved if resolved == voice else f"{voice or '(default)'} -> {resolved}"
        say(f"{strong('Voice')}   {shown}")
        voice = resolved

    job = Job(
        api_key=api_key,
        model=model,
        fmt=fmt,
        fmt_token=fmt_token,
        voice=voice,
        speaker_voices=speaker_voices,
        sample_rate=sample_rate,
        speaking_rate=args.rate,
    )
    if speakers:
        say(strong("Voices"))
        for name in speakers:
            say(f"  {name} -> {job.voice_for(name)}")

    parts = synthesize_all(requests, provider, job, max(1, args.jobs))
    audio = join_audio(parts, fmt, sample_rate)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(audio)
    ok(f"Wrote {out_path}  ({len(audio) / 1024:.0f} KB, {len(requests)} request(s), {provider.name}/{job.model})")
    if args.print_output:
        print(out_path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
