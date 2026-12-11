# Tap: brew tap morris-frank/rig https://github.com/morris-frank/rig
# HEAD-only on purpose: no release tarballs to cut, `brew upgrade --fetch-HEAD` pulls main.
class Nblm < Formula
  desc "NotebookLM notebooks from every account in one TUI; sources in, audio overview out"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/nblm"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "bun"
  depends_on :macos # Chrome's cookies come from the macOS Keychain; afinfo and afconvert are macOS tools

  def install
    (libexec/"tools").install "tools/tui-kit", "tools/nblm"
    (libexec/"package.json").write <<~JSON
      { "name": "rig-nblm", "private": true, "workspaces": ["tools/tui-kit", "tools/nblm"] }
    JSON
    cd(libexec) { system Formula["bun"].opt_bin/"bun", "install", "--production" }
    (bin/"nblm").write <<~SH
      #!/bin/bash
      exec "#{Formula["bun"].opt_bin}/bun" --no-env-file "#{libexec}/tools/nblm/src/main.ts" "$@"
    SH
  end

  test do
    assert_match "Usage", shell_output("#{bin}/nblm --help")
  end
end
