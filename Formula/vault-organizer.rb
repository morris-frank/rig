# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class VaultOrganizer < Formula
  desc "Organize Bitwarden or Vaultwarden items from a catalog you review before sharing"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/vault-organizer"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  # The script is PEP 723: uv resolves its Python on first run. bw does the vault edits.
  depends_on "bitwarden-cli"
  depends_on "uv"

  def install
    bin.install "tools/vault-organizer/vault_organizer.py" => "vault-organizer"
  end

  test do
    assert_match "usage", shell_output("#{bin}/vault-organizer --help")
  end
end
