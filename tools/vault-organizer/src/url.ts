/**
 * The parts of Python 3.13's urllib.parse.urlsplit the organizer relies on (scheme, hostname,
 * username, port, and the ValueErrors it raises), so catalog hostnames and URL validation match.
 */
import { isIPv4, isIPv6 } from "node:net";

export class UrlError extends Error {}

const SCHEME_CHARS = /^[A-Za-z0-9+\-.]+$/;

function checkBracketedHost(hostname: string) {
  if (hostname.startsWith("v")) {
    if (!/^v[a-fA-F0-9]+\..+$/s.test(hostname)) throw new UrlError("IPvFuture address is invalid");
  } else if (!isIPv6(hostname) || isIPv4(hostname)) throw new UrlError(`${hostname} is not a valid IPv6 address`);
}

export function urlsplit(input: string) {
  let url = input.replace(/^[\x00-\x20]+/, "").replace(/[\t\r\n]/g, "");
  let scheme = "";
  const colon = url.indexOf(":");
  if (colon > 0 && /^[A-Za-z]/.test(url) && SCHEME_CHARS.test(url.slice(0, colon))) {
    scheme = url.slice(0, colon).toLowerCase();
    url = url.slice(colon + 1);
  }
  let netloc = "";
  if (url.startsWith("//")) {
    const rest = url.slice(2);
    const end = rest.search(/[/?#]/);
    netloc = end < 0 ? rest : rest.slice(0, end);
    if (netloc.includes("[") !== netloc.includes("]")) throw new UrlError("Invalid IPv6 URL");
    if (netloc.includes("[") && netloc.includes("]")) {
      const hostPort = netloc.slice(netloc.lastIndexOf("@") + 1);
      const open = hostPort.indexOf("[");
      if (open >= 0) {
        if (open > 0) throw new UrlError("Invalid IPv6 URL");
        const inner = hostPort.slice(open + 1);
        const close = inner.indexOf("]");
        const host = close < 0 ? inner : inner.slice(0, close);
        const port = close < 0 ? "" : inner.slice(close + 1);
        if (port && !port.startsWith(":")) throw new UrlError("Invalid IPv6 URL");
        checkBracketedHost(host);
      }
    }
    checkNetloc(netloc);
  }
  const at = netloc.lastIndexOf("@");
  const userinfo = at < 0 ? null : netloc.slice(0, at);
  const hostinfo = netloc.slice(at + 1);
  let hostname: string;
  let port: string;
  const br = hostinfo.indexOf("[");
  if (br >= 0) {
    const bracketed = hostinfo.slice(br + 1);
    const close = bracketed.indexOf("]");
    hostname = close < 0 ? bracketed : bracketed.slice(0, close);
    const after = close < 0 ? "" : bracketed.slice(close + 1);
    const c = after.indexOf(":");
    port = c < 0 ? "" : after.slice(c + 1);
  } else {
    const c = hostinfo.indexOf(":");
    hostname = c < 0 ? hostinfo : hostinfo.slice(0, c);
    port = c < 0 ? "" : hostinfo.slice(c + 1);
  }
  return {
    scheme,
    netloc,
    hostname: hostname ? lowerHost(hostname) : null,
    username: userinfo === null ? null : userinfo.split(":")[0]!,
    get port(): number | null {
      if (!port) return null;
      if (!/^[0-9]+$/.test(port)) throw new UrlError(`Port could not be cast to integer value as ${JSON.stringify(port)}`);
      const n = Number(port);
      if (n > 65535) throw new UrlError("Port out of range 0-65535");
      return n;
    },
  };
}

function lowerHost(h: string) {
  const p = h.indexOf("%");
  return p < 0 ? h.toLowerCase() : h.slice(0, p).toLowerCase() + h.slice(p);
}

function checkNetloc(netloc: string) {
  if (/^[\x00-\x7f]*$/.test(netloc)) return;
  const n = netloc.replace(/[@:#?]/g, "");
  const normal = n.normalize("NFKC");
  if (n === normal) return;
  for (const c of "/?#@:") if (normal.includes(c)) throw new UrlError(`netloc '${netloc}' contains invalid characters under NFKC normalization`);
}

/** The HTTP(S) hostname of a saved URI, or null. */
export function host(uri: string): string | null {
  try {
    const parts = urlsplit(uri);
    if (parts.scheme === "http" || parts.scheme === "https") return parts.hostname;
  } catch (err) {
    if (!(err instanceof UrlError)) throw err;
  }
  return null;
}

// str.isprintable(): no Cc, Cf, Cs, Co, Cn, Zl, Zp, and no Zs other than the plain space
const NOT_PRINTABLE = /[\p{Cc}\p{Cf}\p{Cs}\p{Co}\p{Cn}\p{Zl}\p{Zp}]|(?! )\p{Zs}/u;
export const isPrintable = (s: string) => !NOT_PRINTABLE.test(s);
// str.isspace() for one character
const SPACE = /[\s\x1c-\x1f\x85]/u;

/** A URL safe to save: http(s), a host, no credentials, a positive port, nothing invisible. */
export function isValidUrl(value: string): boolean {
  try {
    const parsed = urlsplit(value);
    return (
      !!host(value) &&
      parsed.username === null &&
      (parsed.port === null || parsed.port > 0) &&
      !value.includes("\\") &&
      ![...value].some((c) => SPACE.test(c) || !isPrintable(c))
    );
  } catch (err) {
    if (err instanceof UrlError) return false;
    throw err;
  }
}
