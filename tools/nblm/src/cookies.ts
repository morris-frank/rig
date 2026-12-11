/**
 * Chrome's cookies for a host, decrypted the way pycookiecheat did it on macOS: the "Chrome Safe
 * Storage" Keychain password through `security`, PBKDF2-SHA1 (salt "saltysalt", 1003 rounds,
 * 16 bytes), AES-128-CBC with an IV of 16 spaces; database version 24+ prefixes the plaintext with
 * the SHA-256 of the host. Nothing here is ever printed.
 */
import { Database } from "bun:sqlite";
import { createDecipheriv, pbkdf2Sync } from "node:crypto";
import { join } from "node:path";
import { capture } from "tui-kit";
import { CHROME_DIR } from "./config";

let keyP: Promise<Buffer> | undefined;

function key(): Promise<Buffer> {
  keyP ??= capture(["security", "find-generic-password", "-w", "-s", "Chrome Safe Storage", "-a", "Chrome"])
    .then((pw) => pbkdf2Sync(pw.replace(/\n$/, ""), "saltysalt", 1003, 16, "sha1"))
    .catch(() => {
      keyP = undefined;
      throw new Error("no Chrome Safe Storage password in the Keychain (allow `security` access to it)");
    });
  return keyP;
}

/** example.com, .example.com, foo.example.com, .foo.example.com: least to most specific. */
export function hostKeys(host: string): string[] {
  if (host === "localhost") return [host];
  const labels = host.split(".");
  const out: string[] = [];
  for (let i = 2; i <= labels.length; i++) {
    const d = labels.slice(-i).join(".");
    out.push(d, "." + d);
  }
  return out;
}

export function decrypt(enc: Uint8Array, k: Buffer, dbVersion: number): string {
  const d = createDecipheriv("aes-128-cbc", k, Buffer.alloc(16, " "));
  d.setAutoPadding(false);
  let out = Buffer.concat([d.update(enc.subarray(3)), d.final()]);
  if (dbVersion >= 24) out = out.subarray(32);
  return out.subarray(0, out.length - out[out.length - 1]!).toString("utf8");
}

const cache = new Map<string, Promise<string>>();

/** The Cookie header for `host` from a Chrome profile, cached per profile and host. */
export function cookies(profile: string, host: string): Promise<string> {
  const id = `${profile}\t${host}`;
  let p = cache.get(id);
  if (!p) {
    p = read(profile, host);
    cache.set(id, p);
    p.catch(() => cache.delete(id));
  }
  return p;
}

async function read(profile: string, host: string): Promise<string> {
  const db = new Database(join(CHROME_DIR, profile, "Cookies"), { readonly: true });
  try {
    let version = 0;
    try {
      const row = db.query("select value from meta where key = 'version'").get() as { value: string } | null;
      if (row) version = parseInt(String(row.value), 10);
    } catch {}
    const jar = new Map<string, string>();
    let k: Buffer | undefined;
    const stmt = db.query("select name, value, encrypted_value from cookies where host_key like ?");
    for (const hk of hostKeys(host)) {
      for (const r of stmt.all(hk) as { name: string; value: string; encrypted_value: Uint8Array }[]) {
        let value = r.value;
        const pre = Buffer.from(r.encrypted_value ?? []).subarray(0, 3).toString();
        if (!value && (pre === "v10" || pre === "v11")) value = decrypt(r.encrypted_value, (k ??= await key()), version);
        jar.set(r.name, value);
      }
    }
    return [...jar].map(([n, v]) => `${n}=${v}`).join("; ");
  } finally {
    db.close();
  }
}
