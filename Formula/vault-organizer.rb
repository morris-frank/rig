# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class VaultOrganizer < Formula
  desc "Organize Bitwarden or Vaultwarden items from a catalog you review before sharing"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/vault-organizer"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "bitwarden-cli" # bw reads the vault and writes the approved edits
  depends_on "bun"

  def install
    (libexec/"tools").install "tools/tui-kit", "tools/vault-organizer"
    (libexec/"package.json").write <<~JSON
      { "name": "rig-vault-organizer", "private": true, "workspaces": ["tools/tui-kit", "tools/vault-organizer"] }
    JSON
    cd(libexec) { system Formula["bun"].opt_bin/"bun", "install", "--production" }
    (bin/"vault-organizer").write <<~SH
      #!/bin/bash
      exec "#{Formula["bun"].opt_bin}/bun" --no-env-file "#{libexec}/tools/vault-organizer/src/main.ts" "$@"
    SH
  end

  test do
    assert_match "Usage", shell_output("#{bin}/vault-organizer --help")
  end
end
